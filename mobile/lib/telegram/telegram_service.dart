// Telegram through TDLib (the official client library): sign-in, chats, the
// .fog documents of a chat, download and sending. No server of our own: Fog is
// a Telegram client like the official apps.
//
// The API identifiers (api_id / api_hash, created by the user on
// my.telegram.org) and the key of TDLib's local database are kept in the
// phone's secure storage (Android Keystore / iOS Keychain).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tdlib/td_runtime.dart' as td;

import '../engine/container.dart' show fogExtension;
import 'td_shared.dart';

enum TgState { notConfigured, starting, waitPhone, waitCode, waitPassword, unsupported, ready, loggingOut, error }

class TgChat {
  final int id;
  final String title;
  final bool private;
  final bool deleted; // a private chat with a deleted account ("Deleted Account")
  final int photoFileId; // small profile picture (0: none)
  final Uint8List? thumb; // tiny blurred picture, shown until the photo is downloaded
  final TgMessage? last; // last message of the chat
  const TgChat(this.id, this.title, this.private,
      {this.deleted = false, this.photoFileId = 0, this.thumb, this.last});
}

/// What the notifications need to know about a chat.
class TgChatInfo {
  final String title;
  final bool muted; // muted in Telegram
  final bool channel;
  const TgChatInfo(this.title, {this.muted = false, this.channel = false});
}

enum TgKind { text, document, photo, other }

/// A message of a chat, reduced to what Fog shows.
class TgMessage {
  final int id;
  final int chatId;
  final DateTime date;
  final bool outgoing;
  final bool pending; // still being sent
  final int senderUserId; // 0 when sent on behalf of a chat
  final TgKind kind;
  final String text; // the text, or the caption of a document / photo
  final String fileName; // document name ('' otherwise)
  final int fileId; // document, or largest size of a photo (0 otherwise)
  final int size;
  final String other; // kind of content when [kind] is other: sticker, video...
  final int albumId; // messages sent together share it (0: alone)
  const TgMessage({
    required this.id,
    required this.chatId,
    required this.date,
    required this.outgoing,
    this.pending = false,
    this.senderUserId = 0,
    required this.kind,
    this.text = '',
    this.fileName = '',
    this.fileId = 0,
    this.size = 0,
    this.other = '',
    this.albumId = 0,
  });

  String get _lower => fileName.toLowerCase();

  /// A PNG sent as a file (lossless): may hide a Fog message.
  bool get isPngFile => kind == TgKind.document && _lower.endsWith('.png');

  /// A .fog container (first messaging format).
  bool get isFogFile => kind == TgKind.document && _lower.endsWith(fogExtension);

  bool get mayHide => isPngFile || isFogFile;

  /// Shown as a picture in the chat.
  bool get isImage =>
      kind == TgKind.photo ||
      (kind == TgKind.document && RegExp(r'\.(png|jpe?g|webp|gif|bmp)$').hasMatch(_lower));
}

/// A TDLib error with Telegram's code, e.g. PHONE_CODE_INVALID.
class TgError implements Exception {
  final String message;
  const TgError(this.message);
  @override
  String toString() => message;
}

class TelegramService extends ChangeNotifier {
  static const _secure = FlutterSecureStorage();
  static const appVersion = TdShared.appVersion;

  TgState state = TgState.notConfigured;
  String? error;
  String? codeInfo; // where the code was sent
  String? passwordHint;
  td.TdClient? _client;
  StreamSubscription<td.AuthorizationState>? _authSub;
  final _newMessages = StreamController<TgMessage>.broadcast();
  final _replaced = StreamController<(int, TgMessage)>.broadcast();
  final _deleted = StreamController<(int, List<int>)>.broadcast();
  final Map<int, Future<String>> _userNames = {};

  /// Messages arriving (or being sent) while the app is open.
  Stream<TgMessage> get newMessages => _newMessages.stream;

  /// (old id, message) when a message being sent got its final id.
  Stream<(int, TgMessage)> get replacedMessages => _replaced.stream;

  /// (chat id, message ids) deleted.
  Stream<(int, List<int>)> get deletedMessages => _deleted.stream;

  /// Set while signed in to Telegram: TDLib is then started with the app, so
  /// that messages can be notified without opening Hermes first.
  static const sessionKey = 'tg_session';

  static Future<bool> hadSession() async => (await SharedPreferences.getInstance()).getBool(sessionKey) ?? false;

  static Future<void> _rememberSession(bool on) async =>
      (await SharedPreferences.getInstance()).setBool(sessionKey, on);

  bool _started = false;

  /// Starts TDLib once (the next calls do nothing).
  Future<void> ensureStarted() async {
    if (_started) return;
    _started = true;
    await init();
  }

  /// Starts TDLib: with the identifiers built into the app, otherwise with
  /// those entered once (developer builds).
  Future<void> init() async {
    _started = true;
    final api = await TdShared.apiCredentials();
    if (api == null) {
      _set(TgState.notConfigured);
      return;
    }
    await _start(api.$1, api.$2);
  }

  /// Saves the API identifiers (my.telegram.org) and starts TDLib.
  Future<void> configure(int apiId, String apiHash) async {
    await _secure.write(key: 'tg_api_id', value: '$apiId');
    await _secure.write(key: 'tg_api_hash', value: apiHash);
    await _start(apiId, apiHash);
  }

  Future<void> _start(int apiId, String apiHash) async {
    _set(TgState.starting);
    try {
      // a push being shown while the app was closed: its TDLib first
      await TdShared.waitForPushHandler();
      final runtime = await TdShared.startRuntime();
      _pushPort ??= TdShared.serveMain(processPush);
      if (_client == null) {
        _client = runtime.createClient();
        await TdShared.rememberClient(_client!.id);
      }
      final client = _client!;
      final parameters = await TdShared.parameters(apiId, apiHash);
      await _authSub?.cancel();
      _authSub = client.authorizationStates.listen((s) => _onAuth(s, parameters));
      client.on<td.UpdateNewMessage>().listen((u) => _newMessages.add(_message(u.message)));
      client.on<td.UpdateMessageSendSucceeded>().listen((u) => _replaced.add((u.oldMessageId, _message(u.message))));
      client.on<td.UpdateDeleteMessages>().listen((u) {
        if (u.isPermanent) _deleted.add((u.chatId, u.messageIds));
      });
    } catch (e) {
      _fail('$e');
    }
  }

  Future<void> _onAuth(td.AuthorizationState s, td.SetTdlibParameters parameters) async {
    try {
      switch (s) {
        case td.AuthorizationStateWaitTdlibParameters():
          await _client!.invoke(parameters);
        case td.AuthorizationStateWaitPhoneNumber():
          _set(TgState.waitPhone);
        case td.AuthorizationStateWaitCode(:final codeInfo):
          this.codeInfo = codeInfo.phoneNumber;
          _set(TgState.waitCode);
        case td.AuthorizationStateWaitPassword(:final passwordHint):
          this.passwordHint = passwordHint;
          _set(TgState.waitPassword);
        case td.AuthorizationStateReady():
          _set(TgState.ready);
          await _rememberSession(true);
        case td.AuthorizationStateLoggingOut() || td.AuthorizationStateClosing():
          _set(TgState.loggingOut);
        case td.AuthorizationStateClosed():
          // after a log-out: a new client to be able to sign in again
          final old = _client;
          _client = null;
          if (old != null) await TdShared.forgetClient(old.id);
          await _rememberSession(false);
          await init();
        default: // email, registration, QR on another device, premium: not handled here
          _set(TgState.unsupported);
      }
    } on td.TdException catch (e) {
      _fail(e.error.message);
    }
  }

  void _set(TgState s) {
    state = s;
    error = null;
    notifyListeners();
  }

  void _fail(String message) {
    error = message;
    notifyListeners();
  }

  Future<T> _call<T extends td.TdObject>(td.TdFunction<T> f) async {
    final client = _client;
    if (client == null) throw const TgError('Telegram is not started');
    try {
      return await client.invoke<T>(f);
    } on td.TdException catch (e) {
      throw TgError(e.error.message);
    }
  }

  ReceivePort? _pushPort;

  // --- push notifications (Android, Firebase) ----------------------------------
  /// Tells Telegram where to send push notifications (encrypted end to end:
  /// only TDLib can read them).
  Future<void> registerPush(String fcmToken) => _call<td.PushReceiverId>(td.RegisterDevice(
        deviceToken: td.DeviceTokenFirebaseCloudMessaging(token: fcmToken, encrypt: true),
        otherUserIds: const [],
      ));

  /// A push received while the app runs: TDLib wakes up and fetches what is
  /// new (the messages then arrive as usual, and are notified).
  Future<void> processPush(String payload) async {
    try {
      await td.TdRuntime.instance?.ensureReceiving(); // frozen in the background
      await _call<td.Ok>(td.ProcessPushNotification(payload: payload));
    } catch (_) {
      // not for us, or nothing to do: the connection brings the news anyway
    }
  }

  // --- sign-in --------------------------------------------------------------
  Future<void> sendPhone(String phone) => _call<td.Ok>(td.SetAuthenticationPhoneNumber(phoneNumber: phone));
  Future<void> sendCode(String code) => _call<td.Ok>(td.CheckAuthenticationCode(code: code));
  Future<void> sendPassword(String password) => _call<td.Ok>(td.CheckAuthenticationPassword(password: password));
  Future<void> logOut() => _call<td.Ok>(const td.LogOut());

  /// Forgets the API identifiers too (after logging out).
  Future<void> forgetConfiguration() async {
    for (final k in ['tg_api_id', 'tg_api_hash']) {
      await _secure.delete(key: k);
    }
  }

  // --- chats ------------------------------------------------------------------
  /// The chats of the main list (most recent first).
  Future<List<TgChat>> chats({int limit = 200}) async {
    try {
      await _call<td.Ok>(td.LoadChats(limit: limit));
    } on TgError {
      // 404: every chat is already loaded
    }
    final ids = await _call<td.Chats>(td.GetChats(limit: limit));
    final out = <TgChat>[];
    for (final id in ids.chatIds) {
      final c = await _call<td.Chat>(td.GetChat(chatId: id));
      final type = c.type;
      var deleted = false;
      if (type is td.ChatTypePrivate) {
        try {
          deleted = (await _call<td.User>(td.GetUser(userId: type.userId))).type is td.UserTypeDeleted;
        } on TgError {
          // unknown user: shown as a normal chat
        }
      }
      final photo = c.photo;
      Uint8List? thumb;
      try {
        final data = photo?.minithumbnail?.data;
        if (data != null && data.isNotEmpty) thumb = base64.decode(data);
      } on FormatException {
        // no blurred picture
      }
      out.add(TgChat(c.id, c.title, type is td.ChatTypePrivate,
          deleted: deleted,
          photoFileId: photo?.small.id ?? 0,
          thumb: thumb,
          last: c.lastMessage == null ? null : _message(c.lastMessage!)));
    }
    return out;
  }

  /// Title and notification settings of a chat (answered from TDLib's cache).
  Future<TgChatInfo> chatInfo(int chatId) async {
    final c = await _call<td.Chat>(td.GetChat(chatId: chatId));
    final type = c.type;
    return TgChatInfo(c.title,
        muted: c.notificationSettings.muteFor > 0,
        channel: type is td.ChatTypeSupergroup && type.isChannel);
  }

  /// The local path of a small file (profile picture), downloaded if needed.
  Future<String?> smallFile(int fileId) async {
    try {
      final path = await downloadPath(fileId);
      return path.isEmpty ? null : path;
    } on TgError {
      return null;
    }
  }

  TgMessage _message(td.Message m) {
    final c = m.content;
    final sender = m.senderId;
    final base = (
      id: m.id,
      chatId: m.chatId,
      date: DateTime.fromMillisecondsSinceEpoch(m.date * 1000),
      outgoing: m.isOutgoing,
      pending: m.sendingState != null,
      sender: sender is td.MessageSenderUser ? sender.userId : 0,
      album: m.mediaAlbumId,
    );
    TgMessage make(TgKind kind, {String text = '', String fileName = '', int fileId = 0, int size = 0, String other = ''}) =>
        TgMessage(
          id: base.id,
          chatId: base.chatId,
          date: base.date,
          outgoing: base.outgoing,
          pending: base.pending,
          senderUserId: base.sender,
          kind: kind,
          text: text,
          fileName: fileName,
          fileId: fileId,
          size: size,
          other: other,
          albumId: base.album,
        );
    switch (c) {
      case td.MessageText():
        return make(TgKind.text, text: c.text.text);
      case td.MessageDocument():
        final f = c.document.document;
        return make(TgKind.document,
            text: c.caption.text, fileName: c.document.fileName, fileId: f.id, size: f.size);
      case td.MessagePhoto():
        final sizes = [...c.photo.sizes]..sort((a, b) => (a.width * a.height).compareTo(b.width * b.height));
        final f = sizes.isEmpty ? null : sizes.last.photo;
        return make(TgKind.photo, text: c.caption.text, fileId: f?.id ?? 0, size: f?.size ?? 0);
      case td.MessageVideo():
        return make(TgKind.other, text: c.caption.text, other: 'video');
      case td.MessageAnimation():
        return make(TgKind.other, text: c.caption.text, other: 'gif');
      case td.MessageVoiceNote():
        return make(TgKind.other, text: c.caption.text, other: 'voice');
      case td.MessageSticker():
        return make(TgKind.other, other: 'sticker');
      default:
        return make(TgKind.other, other: 'other');
    }
  }

  /// The last messages of a chat, most recent first (`before`: older than this id).
  Future<List<TgMessage>> history(int chatId, {int before = 0, int count = 60}) async {
    final out = <TgMessage>[];
    var from = before;
    // TDLib may answer with fewer messages than asked: ask again until enough
    for (var tries = 0; out.length < count && tries < 8; tries++) {
      final r = await _call<td.Messages>(
          td.GetChatHistory(chatId: chatId, fromMessageId: from, offset: 0, limit: count - out.length, onlyLocal: false));
      if (r.messages.isEmpty) break;
      out.addAll(r.messages.map(_message));
      from = r.messages.last.id;
    }
    return out;
  }

  /// Tells Telegram the chat is on screen (live updates) or not anymore.
  Future<void> openChat(int chatId) => _call<td.Ok>(td.OpenChat(chatId: chatId)).catchError((_) => const td.Ok());
  Future<void> closeChat(int chatId) => _call<td.Ok>(td.CloseChat(chatId: chatId)).catchError((_) => const td.Ok());

  /// Marks messages as read (as the official apps do when they are shown).
  Future<void> markRead(int chatId, List<int> ids) async {
    if (ids.isEmpty) return;
    try {
      await _call<td.Ok>(td.ViewMessages(chatId: chatId, messageIds: ids, forceRead: true));
    } on TgError {
      // not important
    }
  }

  /// First and last name of a user (cached).
  Future<String> userName(int userId) => _userNames[userId] ??= () async {
        try {
          final u = await _call<td.User>(td.GetUser(userId: userId));
          return '${u.firstName} ${u.lastName}'.trim();
        } on TgError {
          return '';
        }
      }();

  Future<void> sendText(int chatId, String text) => _call<td.Message>(td.SendMessage(
        chatId: chatId,
        inputMessageContent: td.InputMessageText(
          text: td.FormattedText(text: text, entities: const []),
          clearDraft: true,
        ),
      ));

  /// Downloads a file (waits for the end; kept in TDLib's cache) and returns its local path.
  Future<String> downloadPath(int fileId) async {
    final f = await _call<td.File>(
        td.DownloadFile(fileId: fileId, priority: 16, offset: 0, limit: 0, synchronous: true));
    if (!f.local.isDownloadingCompleted) throw const TgError('download not finished');
    return f.local.path;
  }

  /// Downloads only the start of a file (`bytes` at most) and returns it: the
  /// header of a PNG, with its Fog nonce, without fetching the whole image.
  Future<Uint8List> downloadPrefix(int fileId, int bytes) async {
    final f = await _call<td.File>(
        td.DownloadFile(fileId: fileId, priority: 8, offset: 0, limit: bytes, synchronous: true));
    final want = f.size > 0 ? min(bytes, f.size) : bytes;
    if (!f.local.isDownloadingCompleted && f.local.downloadedPrefixSize < want) {
      throw const TgError('download not finished');
    }
    final raf = await File(f.local.path).open();
    try {
      return await raf.read(want);
    } finally {
      await raf.close();
    }
  }

  /// Downloads a file and returns its bytes.
  Future<Uint8List> download(int fileId) async => File(await downloadPath(fileId)).readAsBytes();

  /// Sends files as documents: never recompressed by Telegram, so PNGs keep
  /// their hidden message. Several files go as albums (10 at most each);
  /// `caption`: visible text, under the first one.
  Future<void> sendFiles(int chatId, List<(String, Uint8List)> files, {String caption = ''}) async {
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/fog_send_${DateTime.now().microsecondsSinceEpoch}');
    await dir.create(recursive: true);
    final contents = <td.InputMessageContent>[];
    for (final (name, bytes) in files) {
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      contents.add(td.InputMessageDocument(
        document: td.InputDocument(document: td.InputFileLocal(path: file.path), disableContentTypeDetection: true),
        caption: contents.isEmpty && caption.isNotEmpty ? td.FormattedText(text: caption, entities: const []) : null,
      ));
    }
    for (var i = 0; i < contents.length; i += 10) {
      final part = contents.sublist(i, min(i + 10, contents.length));
      if (part.length == 1) {
        await _call<td.Message>(td.SendMessage(chatId: chatId, inputMessageContent: part.single));
      } else {
        await _call<td.Messages>(td.SendMessageAlbum(chatId: chatId, inputMessageContents: part));
      }
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _pushPort?.close();
    _newMessages.close();
    _replaced.close();
    _deleted.close();
    super.dispose();
  }
}
