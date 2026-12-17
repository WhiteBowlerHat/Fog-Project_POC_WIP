// Finds the secret messages among the ordinary ones: a PNG sent as a file, in a
// chat that has a Fog key, carrying a Fog nonce, and whose data opens with that
// key (HMAC checked) is a secret message. Everything else is a normal message.
//
// A secret may be spread over many images, sent in several albums (Telegram
// groups 10 files at most) or emails: the images of one secret all carry the same nonce,
// so they are put together by nonce, whatever album they came in, and read
// again each time another one arrives.
//
// Incoming messages are checked as soon as they arrive, even when their chat is
// not open, so that the app can say "secret message received".
//
// Limits, so that a busy chat cannot overload the phone:
// * nothing is downloaded in a chat without a Fog key;
// * a PNG is recognized from its first 64 KB (the nonce is before the pixels);
// * a big secret (more than [largeSecretBytes] of images) is only decrypted
//   once the user has accepted (SecretStatus.large);
// * how far back a chat is searched is chosen in the settings (conversation).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../engine/container.dart';
import '../engine/fog_engine.dart';
import '../messaging/chat_service.dart';
import '../ui/engine_runner.dart';
import 'fog_store.dart';

enum SecretStatus {
  none, // an ordinary message (or an image without Fog data)
  secret, // a hidden message, read with the chat's key
  wrongKey, // Fog data that the chat's key does not open (or images still missing)
  large, // Fog images, but many megabytes: decrypted only if the user accepts
}

class Reveal {
  final SecretStatus status;
  final String? text; // hidden text
  final String? fileName; // or hidden file
  final Uint8List? data;

  /// The messages (images) that carry this secret together.
  final Set<int> ids;

  /// Size of these images (large secrets).
  final int bytes;
  const Reveal(this.status, {this.text, this.fileName, this.data, this.ids = const {}, this.bytes = 0});
  static const none = Reveal(SecretStatus.none);
  bool get isSecret => status == SecretStatus.secret;
}

class SecretFound {
  final ChatMessage message;
  final Reveal reveal;
  const SecretFound(this.message, this.reveal);
}

class SecretDetector extends ChangeNotifier {
  final ChatService service;
  final Map<String, Future<String?>> _nonces = {}; // chat:message -> its Fog nonce (null: none)
  final Map<String, Map<int, ChatMessage>> _sets = {}; // chat:nonce -> the images of one secret
  final Map<String, Future<Reveal>> _results = {}; // chat:nonce (or chat:message for .fog) -> result
  final Map<String, Reveal> _remembered = {}; // chat:message -> secret we sent ourselves
  final Set<String> _announced = {};
  final _found = StreamController<SecretFound>.broadcast();
  final Map<int, int> _unread = {}; // chat id -> secret messages not seen yet
  final Map<int, Timer> _waiting = {}; // chat id -> images still arriving
  final Map<int, List<ChatMessage>> _arrived = {}; // chat id -> these images
  StreamSubscription<ChatMessage>? _sub;

  /// The chat on screen: its secrets are not counted as unread.
  int? openChat;

  /// How long to wait for the next image of a series before reading.
  static const arrivalDelay = Duration(milliseconds: 1500);

  /// Above this size of images, a secret is decrypted only if the user accepts.
  static const largeSecretBytes = 40 * 1024 * 1024;

  /// Bytes read at the start of a PNG to find its nonce.
  static const prefixBytes = 64 * 1024;

  final Set<String> _confirmed = {}; // big secrets the user accepted to decrypt

  SecretDetector(this.service) {
    _sub = service.newMessages.listen((m) {
      if (m.outgoing || !m.mayHide) return;
      // images come one by one: read once none has come for a moment
      _waiting[m.chatId]?.cancel();
      (_arrived[m.chatId] ??= []).add(m);
      _waiting[m.chatId] = Timer(arrivalDelay, () async {
        _waiting.remove(m.chatId);
        final list = _arrived.remove(m.chatId) ?? [m];
        await learn(list); // all the images of a secret before reading it
        for (final x in list) {
          await _announce(x);
        }
      });
    });
  }

  Future<void> _announce(ChatMessage m) async {
    final r = await check(m);
    if (!r.isSecret && r.status != SecretStatus.large) return;
    final id = await _setKey(m);
    if (_found.isClosed || !_announced.add(id)) return; // already said (more images of the same secret)
    if (openChat != m.chatId) {
      _unread[m.chatId] = (_unread[m.chatId] ?? 0) + 1;
      notifyListeners();
    }
    _found.add(SecretFound(m, r));
  }

  /// Secret messages received while the app is open.
  Stream<SecretFound> get found => _found.stream;

  int unread(int chatId) => _unread[chatId] ?? 0;

  /// Secret messages not seen yet, in all chats.
  int get unreadTotal => _unread.values.fold(0, (a, b) => a + b);

  void markSeen(int chatId) {
    if (_unread.remove(chatId) != null) notifyListeners();
  }

  /// Are images still arriving in this chat? (results not final yet)
  bool arriving(int chatId) => _waiting.containsKey(chatId);

  static String _msgKey(ChatMessage m) => '${m.chatId}:${m.id}';

  /// Remembers what a message we just sent hides (no need to read it back).
  void remember(ChatMessage m, Reveal r) => _remembered[_msgKey(m)] = r;

  /// Forgets the results of a chat (its key changed).
  void forgetChat(int chatId) {
    _results.removeWhere((k, _) => k.startsWith('$chatId:'));
    _announced.removeWhere((k) => k.startsWith('$chatId:'));
  }

  Future<String?> _nonce(ChatMessage m) {
    final k = _msgKey(m);
    return _nonces[k] ??= () async {
      try {
        return readFogNonce(await service.downloadPrefix(m.fileId, prefixBytes));
      } catch (_) {
        _nonces.remove(k); // download error: try again next time
        rethrow;
      }
    }();
  }

  /// The key of the result: the secret's nonce, or the message for a .fog file.
  Future<String> _setKey(ChatMessage m) async {
    if (m.isFogFile) return _msgKey(m);
    final n = await _nonce(m);
    return n == null ? _msgKey(m) : '${m.chatId}:n$n';
  }

  /// Puts the images of a loaded history in their sets before reading them,
  /// so that a secret spread over many images is read once, not once per image.
  Future<void> learn(Iterable<ChatMessage> list) async {
    final withKey = <int, bool>{};
    for (final m in list) {
      if (!m.isPngFile || _remembered.containsKey(_msgKey(m))) continue;
      if (!(withKey[m.chatId] ??= await ChatKeys.get(m.chatId) != null)) continue; // no key: nothing fetched
      try {
        final nonce = await _nonce(m);
        if (nonce == null) continue;
        final key = '${m.chatId}:n$nonce';
        final set = _sets[key] ??= {};
        if (set.containsKey(m.id)) continue;
        set[m.id] = m;
        _results.remove(key);
      } catch (_) {
        // download error: check() tries again
      }
    }
  }

  /// Does this message hide something? Ordinary messages answer at once; the
  /// images of a secret give the same result, with all their ids. A big
  /// secret answers SecretStatus.large until `confirmed` is given once.
  Future<Reveal> check(ChatMessage m, {bool confirmed = false}) async {
    if (!m.mayHide) return Reveal.none;
    final mine = _remembered[_msgKey(m)];
    if (mine != null) return mine;
    if (await ChatKeys.get(m.chatId) == null) return Reveal.none; // no key: nothing is downloaded
    try {
      if (m.isFogFile) {
        final key = _msgKey(m);
        if (confirmed) _confirmed.add(key);
        if (m.size > largeSecretBytes && !_confirmed.contains(key)) {
          return Reveal(SecretStatus.large, ids: {m.id}, bytes: m.size);
        }
        return await (_results[key] ??= _readFog(m));
      }
      final nonce = await _nonce(m);
      if (nonce == null) return Reveal.none; // an ordinary PNG
      final key = '${m.chatId}:n$nonce';
      final set = _sets[key] ??= {};
      if (!set.containsKey(m.id)) {
        set[m.id] = m;
        _results.remove(key); // one more image: read again
      }
      if (confirmed) _confirmed.add(key);
      final bytes = set.values.fold(0, (a, x) => a + x.size);
      if (bytes > largeSecretBytes && !_confirmed.contains(key)) {
        return Reveal(SecretStatus.large, ids: set.keys.toSet(), bytes: bytes);
      }
      return await (_results[key] ??= _readSet(m.chatId, set.values.toList()));
    } catch (_) {
      return Reveal.none; // download error...: tried again next time
    }
  }

  Future<Reveal> _readFog(ChatMessage m) async {
    try {
      final pkg = unpackFog(await File(await service.downloadPath(m.fileId)).readAsBytes());
      return await _recover(m.chatId, pkg.images, pkg.nonce, {m.id});
    } on FogException {
      return Reveal.none;
    }
  }

  Future<Reveal> _readSet(int chatId, List<ChatMessage> set) async {
    final images = [
      for (final x in set) InputImage(x.fileName, await File(await service.downloadPath(x.fileId)).readAsBytes()),
    ];
    return _recover(chatId, images, null, {for (final x in set) x.id});
  }

  Future<Reveal> _recover(int chatId, List<InputImage> images, String? nonce, Set<int> ids) async {
    final key = await ChatKeys.get(chatId);
    if (key == null) return Reveal.none;
    try {
      final r = await runEngineQuietly({
        'op': 'recover',
        'key': key,
        'images': [for (final i in images) [i.name, i.bytes]],
        'nonce': nonce,
      });
      final name = r['fileName'] as String;
      final data = r['data'] as Uint8List;
      return name == textMessageName
          ? Reveal(SecretStatus.secret, text: utf8.decode(data, allowMalformed: true), ids: ids)
          : Reveal(SecretStatus.secret, fileName: name, data: data, ids: ids);
    } on FogException {
      return Reveal(SecretStatus.wrongKey, ids: ids);
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    for (final t in _waiting.values) {
      t.cancel();
    }
    _found.close();
    super.dispose();
  }
}
