// Hermes over email: the user's own mailbox (IMAP to read, SMTP to send),
// shown as chats, one per correspondent. No server of our own: Fog is a mail
// app like any other, that only shows the emails sent by Fog (invisible
// header, see mail_format.dart) and the replies to them.
//
// The connections are always encrypted (TLS, certificate checked). The
// password stays in the phone's secure storage (Android Keystore / iOS
// Keychain) and only goes to the user's provider; with Gmail there is none, the
// user signs in with Google (google_auth.dart). The messages stay in the
// mailbox: they are read again at each launch, the attachments being kept in
// the app's temporary folder until the user signs out.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:enough_mail/enough_mail.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../messaging/chat_service.dart';
import 'google_auth.dart';
import 'mail_format.dart';

enum MailState { starting, signedOut, ready }

class MailAccount {
  final String address;
  final String name; // shown to the correspondents ('' : none)
  final String password;
  final bool google; // signed in with Google: no password
  final MailServers servers;
  const MailAccount(
      {required this.address, this.name = '', this.password = '', this.google = false, required this.servers});

  String encode() => jsonEncode({
        'v': 1,
        'address': address,
        'name': name,
        'password': password,
        if (google) 'google': true,
        'imap': [servers.imapHost, servers.imapPort],
        'smtp': [servers.smtpHost, servers.smtpPort, servers.smtpStartTls],
      });

  static MailAccount? decode(String? raw) {
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw) as Map<String, Object?>;
      final i = j['imap'] as List, s = j['smtp'] as List;
      return MailAccount(
        address: j['address'] as String,
        name: j['name'] as String,
        password: j['password'] as String,
        google: j['google'] == true,
        servers: MailServers(i[0] as String, s[0] as String,
            imapPort: i[1] as int, smtpPort: s[1] as int, smtpStartTls: s[2] as bool),
      );
    } catch (_) {
      return null;
    }
  }
}

/// An attachment.
class _File {
  final String name;
  final int size;
  final String partId; // where it is in the email
  final String? encoding;
  String? path; // on the phone, once downloaded
  _File(this.name, this.size, this.partId, this.encoding, {this.path});
}

/// An email shown in a chat.
class _Mail {
  final String key; // recognizes it in INBOX, Sent and among those just sent
  final String peer; // address of the correspondent
  final DateTime date;
  final bool outgoing;
  final bool fog; // written by Fog (otherwise a reply from a mail app)
  final String messageId;
  final List<String> references;
  final String subject;
  final List<_File> files;
  final String? warning;
  int base = 0; // number of its first message
  bool pending = false;
  bool seen;
  String folder = '';
  int uid = 0; // 0: not seen on the server yet
  String? text; // null: not downloaded yet
  String? textPart; // null: no text
  String? textEncoding;
  ContentTypeHeader? textType;
  bool get isHtml => textType?.mediaType.sub == MediaSubtype.textHtml;

  _Mail({
    required this.key,
    required this.peer,
    required this.date,
    required this.outgoing,
    required this.fog,
    required this.messageId,
    this.references = const [],
    this.subject = '',
    this.files = const [],
    this.warning,
    this.seen = true,
    this.text,
  });
}

/// The few headers read for every recent email, to find those of Fog.
class _Head {
  final String folder;
  final bool sent; // in the Sent folder
  final int uid;
  final DateTime date;
  final bool seen;
  final String? fogId;
  final String? from; // null: none, or several
  final String? to;
  final String messageId;
  final List<String> references;
  _Head(this.folder, this.sent, this.uid, this.date, this.seen, this.fogId, this.from, this.to, this.messageId,
      this.references);

  String? get peer => sent ? to : from;

  /// The same email has the same key in Sent and when just sent; a
  /// correspondent cannot use the key of another one.
  String get key => '$peer ${fogId ?? (messageId.isNotEmpty ? messageId : '$folder:$uid')}';
}

class _Folder {
  final String path;
  final bool sent;
  int lastUid = 0; // the emails up to this one were looked at
  int? validity;
  _Folder(this.path, this.sent);
}

/// In the background (big attachments), in its own function: the isolate only
/// receives the draft, not the service.
Future<String> _buildAside(MailDraft d) => Isolate.run(() => buildMail(d));

class MailService extends ChatService {
  static const _secure = FlutterSecureStorage();
  static const _accountKey = 'mail_account';
  static const _contactsKey = 'mail_contacts';

  /// Files of one email: about 19 MB once encoded, accepted everywhere.
  static const maxFilesPerMail = 14 * 1024 * 1024;

  /// How many emails are looked at in each folder to find those of Fog.
  static const recentMails = 500;

  /// Only for the tests, with a mail server on the same computer.
  final bool plainForTests;
  final Directory? _cacheForTests;

  /// Time left to the provider to put a copy of an email in Sent by itself.
  final Duration sentDelay;

  final GoogleAuth google;
  final MailServers _gmail;

  MailService(
      {this.plainForTests = false,
      Directory? cacheDir,
      this.sentDelay = const Duration(seconds: 2),
      GoogleAuth? google,
      MailServers? gmailForTests})
      : _cacheForTests = cacheDir,
        google = google ?? GoogleAuth(),
        _gmail = gmailForTests ?? providerFor('x@gmail.com')!.servers!;

  MailState state = MailState.starting;
  MailAccount? account;
  MailProvider? _provider;

  final _new = StreamController<ChatMessage>.broadcast();
  final _replaced = StreamController<(int, ChatMessage)>.broadcast();
  final _deleted = StreamController<(int, List<int>)>.broadcast();

  final Map<String, _Mail> _mails = {}; // key -> email
  final Map<int, _Mail> _byBase = {}; // number of its first message -> email
  final Map<String, String> _names = {}; // address -> name given by the sender
  final Map<String, String> _contacts = {}; // addresses added by the user -> name
  final Map<int, String> _addresses = {}; // chat id -> address
  final Set<String> _threads = {}; // Message-IDs of the emails shown
  List<_Folder>? _folders;
  bool _synced = false; // the recent emails were read once
  ServiceError? _refusal; // sign-in refused: do not insist (locked accounts)
  final Map<String, Future<String>> _downloads = {};

  ImapClient? _client;
  String? _selected;
  Future<void> _queue = Future.value(); // one IMAP operation at a time
  Timer? _timer;
  bool _foreground = true;
  int _ticks = 0;
  int _session = 0; // changes at each sign-in / sign-out

  static const _quick = Duration(seconds: 25);
  static const _long = Duration(minutes: 4);

  @override
  Stream<ChatMessage> get newMessages => _new.stream;
  @override
  Stream<(int, ChatMessage)> get replacedMessages => _replaced.stream;
  @override
  Stream<(int, List<int>)> get deletedMessages => _deleted.stream;
  @override
  String get errorKey => 'mail_error';

  bool get _checksSender => plainForTests || (_provider?.checksSender ?? false);

  @override
  List<String> get clearNotices => ['mail_clear_notice', if (!_checksSender) 'mail_sender_not_checked'];
  @override
  int? get maxCoverPixels => 4000000;
  @override
  bool get newChatsAppear => true;
  @override
  bool get oneMessagePerAlbum => true;

  // --- account ---------------------------------------------------------------
  bool _started = false;

  /// Reads the saved account once and starts following the mailbox.
  Future<void> ensureStarted() async {
    if (_started) return;
    _started = true;
    MailAccount? a;
    try {
      a = MailAccount.decode(await _secure.read(key: _accountKey));
      if (a != null) _readContacts(await _secure.read(key: _contactsKey));
    } catch (e) {
      debugPrint('mail account unreadable: ${e.runtimeType}');
    }
    if (a == null) {
      state = MailState.signedOut;
      notifyListeners();
      return;
    }
    _use(a);
  }

  void _use(MailAccount a) {
    _session++;
    account = a;
    _provider = providerFor(a.address) ?? providerOfHost(a.servers.imapHost);
    _refusal = null;
    state = MailState.ready;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      // less often in the background
      if (!_foreground && ++_ticks % 3 != 0) return;
      unawaited(refresh().catchError((_) {}));
    });
    unawaited(refresh().catchError((_) {}));
    notifyListeners();
  }

  /// Signs in: the password is tried for reading and for sending, then saved.
  Future<void> signIn(MailAccount a) async {
    _started = true;
    await _drop();
    account = a;
    _provider = providerFor(a.address) ?? providerOfHost(a.servers.imapHost);
    try {
      await _lock(_connect);
      await _leaveSmtp(await _smtp());
      await _secure.write(key: _accountKey, value: a.encode());
    } catch (e) {
      account = null;
      await _drop();
      throw _asError(e);
    }
    _use(a);
  }

  /// Signs in with Google's own screen; false if the user gave up. `address`:
  /// the Gmail address typed, otherwise Google offers those of the phone.
  Future<bool> signInWithGoogle({String? address, String name = ''}) async {
    final chosen = await google.choose(address);
    if (chosen == null) return false;
    try {
      await signIn(MailAccount(address: chosen, name: name, google: true, servers: _gmail));
    } on ServiceError catch (e) {
      // otherwise Google would give the same account again without asking
      if (_lostAccess(e)) await google.forget(chosen).timeout(_quick, onTimeout: () {});
      rethrow;
    }
    return true;
  }

  static bool _lostAccess(ServiceError e) => e.key == 'mail_google_again' || e.key == 'mail_google_refused';

  /// Google no longer lets Fog in: the user has to sign in again.
  bool get googleLost => (account?.google ?? false) && _refusal != null;

  /// Asks Google again for the same account; false if the user gave up.
  Future<bool> reconnectGoogle() async {
    final a = account;
    if (a == null) return false;
    final chosen = await google.choose(a.address);
    if (chosen == null) return false;
    if (chosen != a.address) {
      throw ServiceError('another account', key: 'mail_google_other', args: {'address': a.address});
    }
    await _lock(_drop); // start again with the new access
    await refresh(insist: true);
    return true;
  }

  Future<void> signOut() async {
    final a = account;
    _session++;
    _timer?.cancel();
    await _secure.delete(key: _accountKey);
    await _secure.delete(key: _contactsKey);
    account = null;
    for (final m in <Map<Object?, Object?>>[_mails, _byBase, _names, _contacts, _addresses, _downloads]) {
      m.clear();
    }
    _threads.clear();
    _synced = false;
    _refusal = null;
    state = MailState.signedOut;
    notifyListeners();
    await _drop();
    if (a != null && a.google) await google.forget(a.address).timeout(_quick, onTimeout: () {});
    try {
      final dir = await _cache();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // temporary folder: the system empties it
    }
  }

  /// The app is on screen, or not anymore.
  void setForeground(bool on) {
    if (on && !_foreground && state == MailState.ready) unawaited(refresh().catchError((_) {}));
    _foreground = on;
  }

  // --- contacts --------------------------------------------------------------
  void _readContacts(String? raw) {
    if (raw == null) return;
    try {
      (jsonDecode(raw) as Map).forEach((k, v) => _contacts['$k'] = '$v');
    } catch (_) {
      // unreadable list: the chats still come from the emails
    }
  }

  /// Adds a correspondent to write to; returns the chat.
  Future<ChatEntry> addContact(String address, String name) async {
    _contacts[address] = name.trim();
    await _secure.write(key: _contactsKey, value: jsonEncode(_contacts));
    return _entry(address, _of(address).firstOrNull);
  }

  String _title(String address) {
    final c = _contacts[address] ?? '';
    return c.isNotEmpty ? c : (_names[address] ?? address);
  }

  int _chat(String address) {
    final id = mailChatId(address);
    _addresses[id] = address;
    return id;
  }

  ChatEntry _entry(String address, _Mail? last) {
    final title = _title(address);
    return ChatEntry(_chat(address), title, true,
        subtitle: title == address ? null : address, last: last == null ? null : _messages(last).first);
  }

  // --- connections -----------------------------------------------------------
  Future<T> _lock<T>(Future<T> Function() f) {
    final r = _queue.then((_) => f());
    _queue = r.then((_) {}, onError: (_) {});
    return r;
  }

  Future<void> _drop() async {
    final c = _client;
    _client = null;
    _selected = null;
    try {
      await c?.disconnect().timeout(const Duration(seconds: 3));
    } catch (_) {
      // already closed
    }
  }

  /// Opens a connection with what proves who the user is: the password, or a
  /// token from Google (asked again once if the server does not want it).
  Future<T> _identified<T>(MailAccount a, Future<T> Function(String secret) open, {bool sending = false}) async {
    final session = _session;
    try {
      if (!a.google) return await open(a.password);
      for (var again = false;; again = true) {
        final token = await google.token(a.address).timeout(_quick);
        if (token == null) throw const ServiceError('no token', key: 'mail_google_again');
        try {
          return await open(token);
        } on ServiceError catch (e) {
          if (e.key != 'mail_bad_login') rethrow;
          await google.drop(token);
          if (again) throw ServiceError(e.message, key: 'mail_google_refused');
        }
      }
    } on ServiceError catch (e) {
      if ((_lostAccess(e) || (e.key == 'mail_bad_login' && !sending)) && session == _session && state == MailState.ready) {
        _refusal = e;
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<ImapClient> _connect() async {
    final a = account;
    if (a == null) throw const ServiceError('signed out', key: 'mail_signed_out');
    final open = _client;
    if (open != null && open.isConnected && open.isLoggedIn) return open;
    await _drop();
    final session = _session;
    final c = await _identified(a, (secret) => _openImap(a, secret));
    if (_refusal != null && session == _session) {
      _refusal = null;
      notifyListeners();
    }
    return _client = c;
  }

  Future<ImapClient> _openImap(MailAccount a, String secret) async {
    final s = a.servers;
    final c = ImapClient(defaultWriteTimeout: _quick, defaultResponseTimeout: _quick);
    try {
      await c.connectToServer(s.imapHost, s.imapPort, isSecure: !plainForTests);
      final user = (_provider?.localLogin ?? false) ? a.address.split('@').first : a.address;
      try {
        await (a.google ? c.authenticateWithOAuth2(a.address, secret) : c.login(user, secret));
      } on ImapException catch (e) {
        throw ServiceError('${e.message}', key: 'mail_bad_login');
      }
    } catch (_) {
      unawaited(c.disconnect().catchError((_) {}));
      rethrow;
    }
    return c;
  }

  /// Runs an operation on the mailbox; tried again once after a lost connection.
  Future<T> _imap<T>(Future<T> Function(ImapClient c) f, {Duration timeout = _quick}) => _lock(() async {
        final session = _session;
        for (var again = false;; again = true) {
          try {
            final c = await _connect();
            return await f(c).timeout(timeout);
          } catch (e) {
            final said = e is ServiceError || (e is ImapException && (_client?.isConnected ?? false));
            if (!said) await _drop();
            if (said || again || session != _session) throw _asError(e);
          }
        }
      });

  Future<Mailbox> _select(ImapClient c, String path) async {
    _selected = null;
    final box = await c.selectMailboxByPath(path);
    _selected = path;
    return box;
  }

  Future<SmtpClient> _smtp() async {
    final a = account;
    if (a == null) throw const ServiceError('signed out', key: 'mail_signed_out');
    return _identified(a, (secret) => _openSmtp(a, secret), sending: true);
  }

  Future<SmtpClient> _openSmtp(MailAccount a, String secret) async {
    final s = a.servers;
    final c = SmtpClient('[127.0.0.1]');
    try {
      await c.connectToServer(s.smtpHost, s.smtpPort, isSecure: !plainForTests && !s.smtpStartTls);
      await c.ehlo().timeout(_quick);
      // the password never goes out before the encryption: an error stops here
      if (s.smtpStartTls && !plainForTests) await c.startTls().timeout(_quick);
      try {
        await c
            .authenticate(
                a.address,
                secret,
                a.google
                    ? AuthMechanism.xoauth2
                    : c.serverInfo.supportsAuth(AuthMechanism.plain)
                        ? AuthMechanism.plain
                        : AuthMechanism.login)
            .timeout(_quick);
      } on SmtpException catch (e) {
        throw ServiceError('${e.message}', key: 'mail_bad_login');
      }
      return c;
    } catch (_) {
      unawaited(c.disconnect().catchError((_) {}));
      rethrow;
    }
  }

  static Future<void> _leaveSmtp(SmtpClient c) async {
    try {
      await c.quit().timeout(const Duration(seconds: 3));
    } catch (_) {
      // the server may close first
    }
    unawaited(c.disconnect().catchError((_) {}));
  }

  static ServiceError _asError(Object e) => switch (e) {
        ServiceError() => e,
        TlsException() => ServiceError('$e', key: 'mail_tls'),
        SocketException() || TimeoutException() => ServiceError('$e', key: 'mail_no_network'),
        ImapException() => ServiceError('${e.message}'),
        SmtpException() => ServiceError('${e.message}'),
        _ => ServiceError('$e'),
      };

  // --- reading the mailbox -----------------------------------------------------
  Future<List<_Folder>> _findFolders(ImapClient c) async {
    final known = _folders;
    if (known != null && _synced) return known;
    final names = RegExp(
        r"^(sent|sent messages|sent items|sent mail|envoyés|éléments envoyés|messages envoyés|outbox|gesendet)$",
        caseSensitive: false);
    Future<Mailbox?> find() async {
      final all = (await c.listMailboxes(recursive: true)).where((b) => !b.isNotSelectable).toList();
      return all.where((b) => b.isSent).firstOrNull ?? all.where((b) => names.hasMatch(b.name.trim())).firstOrNull;
    }

    var sent = await find();
    for (final path in ['Sent', 'INBOX.Sent']) {
      if (sent != null) break;
      try {
        await c.createMailbox(path);
      } on ImapException {
        // refused, or created but not listed the way the library expects
      }
      sent = await find();
    }
    // (without a Sent folder, what is sent is only shown until the app closes)
    return _folders = [_Folder('INBOX', false), if (sent != null) _Folder(sent.path, true)];
  }

  static DateTime _date(String? internal, String? header) {
    // "17-Dec-2026 14:03:22 +0100": when the server received it
    final m = RegExp(r'^\s*(\d{1,2})-([A-Za-z]{3})-(\d{4}) (\d\d):(\d\d):(\d\d) ([+-])(\d\d)(\d\d)')
        .firstMatch(internal ?? '');
    if (m != null) {
      const months = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];
      int n(int g) => int.parse(m.group(g)!);
      final zone = Duration(hours: n(8), minutes: n(9)) * (m.group(7) == '-' ? -1 : 1);
      final month = months.indexOf(m.group(2)!.toLowerCase()) + 1;
      if (month > 0) return DateTime.utc(n(3), month, n(1), n(4), n(5), n(6)).subtract(zone).toLocal();
    }
    try {
      final d = header == null ? null : DateCodec.decodeDate(header);
      if (d != null && d.year > 2000 && d.isBefore(DateTime.now())) return d.toLocal();
    } catch (_) {
      // unreadable date
    }
    return DateTime.now();
  }

  static List<MailAddress>? _people(MimeMessage m, String header) {
    try {
      return m.decodeHeaderMailAddressValue(header);
    } catch (_) {
      return null;
    }
  }

  static String? _single(List<MailAddress>? list) =>
      list == null || list.length != 1 ? null : normalAddress(list.single.email);

  /// The headers of the emails not looked at yet in a folder, the last email
  /// seen and the numbering of the folder.
  Future<(List<_Head>, int, int?)> _heads(ImapClient c, _Folder f) async {
    final box = await _select(c, f.path);
    final renumbered = f.validity != null && box.uidValidity != f.validity;
    final last = renumbered ? 0 : f.lastUid;
    final next = box.uidNext;
    if (box.messagesExists == 0 || (next != null && last > 0 && next <= last + 1)) {
      return (const <_Head>[], max(last, (next ?? 1) - 1), box.uidValidity);
    }
    const what = '(UID INTERNALDATE FLAGS BODY.PEEK[HEADER.FIELDS '
        '(X-FOG FROM TO DATE MESSAGE-ID IN-REPLY-TO REFERENCES)])';
    final r = last == 0
        ? await c.fetchMessages(
            MessageSequence.fromRange(max(1, box.messagesExists - recentMails + 1), box.messagesExists), what,
            responseTimeout: _long)
        : await c.uidFetchMessages(MessageSequence.fromRangeToLast(last + 1, isUidSequence: true), what,
            responseTimeout: _long);
    final out = <_Head>[];
    var top = last;
    for (final m in r.messages) {
      final uid = m.uid;
      if (uid == null || uid <= last) continue; // "n:*" always gives the last email
      top = max(top, uid);
      out.add(_Head(
        f.path,
        f.sent,
        uid,
        _date(m.internalDate, m.getHeaderValue('date')),
        m.flags?.any((x) => x.toLowerCase() == r'\seen') ?? false,
        parseFogHeader(m.getHeaderValue('x-fog')),
        _single(_people(m, 'from')),
        _single(_people(m, 'to')),
        messageIds(m.getHeaderValue('message-id')).firstOrNull ?? '',
        [...messageIds(m.getHeaderValue('references')), ...messageIds(m.getHeaderValue('in-reply-to'))],
      ));
    }
    return (out, top, box.uidValidity);
  }

  Future<void>? _refreshing;

  /// Looks for new emails (and the recent ones, the first time).
  Future<void> refresh({bool insist = false}) {
    final refusal = _refusal;
    if (refusal != null && !insist) return Future.error(refusal);
    return _refreshing ??= _imap(_sync, timeout: _long).whenComplete(() => _refreshing = null);
  }

  static int _byArrival(_Head a, _Head b) =>
      mailMessageId(a.date, a.uid).compareTo(mailMessageId(b.date, b.uid));

  Future<void> _sync(ImapClient c) async {
    final session = _session;
    final folders = await _findFolders(c);
    final found = <(_Folder, List<_Head>, int, int?)>[];
    for (final f in folders) {
      final (heads, last, validity) = await _heads(c, f);
      found.add((f, heads, last, validity));
    }
    final heads = [for (final x in found) ...x.$2]..sort(_byArrival);
    final wroteTo = {for (final m in _mails.values) if (m.outgoing) m.peer, ..._contacts.keys};
    final peers = {for (final m in _mails.values) m.peer, ..._contacts.keys};
    final threads = {..._threads};
    final chosen = <_Head>[];
    // first the emails of Fog, then the replies to them from ordinary mail
    // apps, only from (or to) people Fog is in contact with
    for (final h in heads) {
      final peer = h.peer;
      if (h.fogId == null || peer == null) continue;
      chosen.add(h);
      peers.add(peer);
      if (h.sent) wroteTo.add(peer);
      if (h.messageId.isNotEmpty) threads.add(h.messageId);
    }
    for (final h in heads) {
      final peer = h.peer;
      if (h.fogId != null || peer == null || !h.references.any(threads.contains)) continue;
      if (!(h.sent ? peers : wroteTo).contains(peer)) continue;
      chosen.add(h);
      if (h.messageId.isNotEmpty) threads.add(h.messageId);
    }
    final fresh = <String, _Head>{};
    for (final h in chosen) {
      final known = _mails[h.key];
      if (known == null) {
        // an email to oneself is in both folders: shown as sent
        if (h.sent || !fresh.containsKey(h.key)) fresh[h.key] = h;
      } else if (known.outgoing == h.sent) {
        known
          ..folder = h.folder
          ..uid = h.uid;
      }
    }
    final added = <_Mail>[];
    for (final f in folders) {
      final here = fresh.values.where((h) => h.folder == f.path).toList();
      if (here.isEmpty) continue;
      if (_selected != f.path) await _select(c, f.path);
      for (var i = 0; i < here.length; i += 50) {
        final part = {for (final h in here.skip(i).take(50)) h.uid: h};
        final r = await c.uidFetchMessages(MessageSequence.fromIds(part.keys.toList(), isUid: true),
            '(UID BODYSTRUCTURE BODY.PEEK[HEADER])',
            responseTimeout: _long);
        for (final m in r.messages) {
          final h = part.remove(m.uid);
          if (h != null) added.add(_read(h, m));
        }
      }
    }
    added.sort((a, b) => mailMessageId(a.date, a.uid).compareTo(mailMessageId(b.date, b.uid)));
    if (_synced) await _loadTexts(c, added);
    if (session != _session) return; // signed out meanwhile
    added.removeWhere((m) => _mails.containsKey(m.key));
    final firstTime = !_synced;
    for (final m in added) {
      _register(m, live: !firstTime);
    }
    for (final (f, _, last, validity) in found) {
      f
        ..lastUid = last
        ..validity = validity;
    }
    _synced = true;
    if (!firstTime) {
      for (final m in added) {
        _messages(m).reversed.forEach(_new.add);
      }
    }
  }

  /// Puts together what the server says of an email of Fog (or a reply).
  _Mail _read(_Head h, MimeMessage m) {
    final peer = h.peer!;
    var check = SenderCheck.unknown;
    if (!h.sent) {
      final servers = plainForTests ? const ['mx.test'] : trustedServers(_provider);
      check = checkSender(
          [for (final x in m.getHeader('authentication-results') ?? const <Header>[]) x.value ?? ''], peer, servers);
      if (check != SenderCheck.failed) {
        final name = (_people(m, 'from')?.firstOrNull?.personalName ?? '')
            .replaceAll(RegExp(r'[\x00-\x1f\x7f\u202a-\u202e\u2066-\u2069]'), '')
            .trim();
        // a name that looks like another address would be misleading
        if (name.isNotEmpty && !name.contains('@')) {
          _names[peer] = name.length <= 60 ? name : name.substring(0, 60);
        }
      }
    }
    final files = <_File>[];
    BodyPart? plain, html;
    void walk(BodyPart p) {
      final children = p.parts;
      final type = p.contentType?.mediaType;
      if (children != null && children.isNotEmpty) {
        if (type?.sub != MediaSubtype.messageRfc822) children.forEach(walk); // (not inside a forwarded email)
        return;
      }
      final attached = p.contentDisposition?.disposition == ContentDisposition.attachment;
      final name = MailCodec.decodeHeader(p.contentDisposition?.filename ?? p.contentType?.parameters['name']);
      if (!attached && name == null && type?.sub == MediaSubtype.textPlain) {
        plain ??= p;
      } else if (!attached && name == null && type?.sub == MediaSubtype.textHtml) {
        html ??= p;
      } else if ((attached || (name != null && p.cid == null)) && files.length < maxMailParts) {
        // (pictures placed inside an HTML text, like signatures, are left out)
        final size = p.size ?? 0;
        files.add(_File(safeFileName(name), p.encoding?.toLowerCase() == 'base64' ? size * 3 ~/ 4 : size,
            p.fetchId ?? '1', p.encoding));
      }
    }

    final body = m.body;
    if (body != null) walk(body);
    final text = plain ?? html;
    var subject = '';
    try {
      subject = m.decodeSubject() ?? '';
    } catch (_) {
      // unreadable subject
    }
    return _Mail(
      key: h.key,
      peer: peer,
      date: h.date,
      outgoing: h.sent,
      fog: h.fogId != null,
      messageId: h.messageId,
      references: h.references.toSet().toList(),
      subject: subject,
      files: files,
      seen: h.seen || h.sent,
      warning: h.sent || check == SenderCheck.verified
          ? null
          : check == SenderCheck.failed
              ? forgedSender
              // otherwise said once for the whole chat (clearNotices)
              : (_checksSender ? 'mail_sender_unknown' : null),
      text: text == null ? '' : null,
    )
      ..folder = h.folder
      ..uid = h.uid
      ..textPart = text == null ? null : (text.fetchId ?? '1')
      ..textEncoding = text?.encoding
      ..textType = text?.contentType;
  }

  /// `live`: it has just arrived or been sent, so it goes after the others of
  /// its chat, even if the clocks of the phone and the server differ.
  void _register(_Mail m, {required bool live}) {
    var base = mailMessageId(m.date, m.uid);
    if (live) {
      for (final x in _mails.values) {
        if (x.peer == m.peer && x.base >= base) base = x.base + maxMailParts;
      }
    }
    while (_byBase.containsKey(base)) {
      base += maxMailParts;
    }
    m.base = base;
    _byBase[base] = m;
    _mails[m.key] = m;
    if (m.messageId.isNotEmpty) _threads.add(m.messageId);
    _chat(m.peer);
  }

  static const _maxText = 200000; // bytes read of a text

  Future<void> _loadTexts(ImapClient c, Iterable<_Mail> list) async {
    final groups = <(String, String), List<_Mail>>{};
    for (final m in list) {
      if (m.text == null && m.textPart != null && m.uid != 0) (groups[(m.folder, m.textPart!)] ??= []).add(m);
    }
    for (final e in groups.entries) {
      final (folder, part) = e.key;
      if (_selected != folder) await _select(c, folder);
      for (var i = 0; i < e.value.length; i += 50) {
        final byUid = {for (final m in e.value.skip(i).take(50)) m.uid: m};
        final r = await c.uidFetchMessages(MessageSequence.fromIds(byUid.keys.toList(), isUid: true),
            '(UID BODY.PEEK[$part]<0.$_maxText>)',
            responseTimeout: _long);
        for (final x in r.messages) {
          final m = byUid[x.uid];
          if (m != null) m.text = _decodeText(m, x.getPart(part)?.mimeData);
        }
      }
    }
  }

  static String _decodeText(_Mail m, MimeData? data) {
    if (data == null) return '';
    String raw;
    try {
      raw = data.decodeText(m.textType, m.textEncoding);
    } catch (_) {
      return '';
    }
    raw = raw.replaceAll('\r\n', '\n');
    var s = m.isHtml ? htmlToText(raw) : raw;
    if (!m.fog) {
      final bare = stripQuoted(s);
      if (bare.isNotEmpty) s = bare;
    }
    s = s.trimRight();
    return s.length <= 20000 ? s : '${s.substring(0, 20000)}...';
  }

  /// The messages of an email, most recent first: one per file, the text being
  /// the caption of the first one; or the text alone.
  List<ChatMessage> _messages(_Mail m) {
    final chat = _chat(m.peer);
    ChatMessage make(int i, {_File? file}) => ChatMessage(
          id: m.base + i,
          chatId: chat,
          date: m.date,
          outgoing: m.outgoing,
          pending: m.pending,
          kind: file == null ? ContentKind.text : ContentKind.document,
          text: i == 0 ? m.text ?? '' : '',
          fileName: file?.name ?? '',
          fileId: file == null ? 0 : m.base + i,
          size: file?.size ?? 0,
          albumId: m.files.length > 1 ? m.base : 0,
          warning: i == 0 ? m.warning : null,
        );
    if (m.files.isEmpty) return [make(0)];
    return [for (var i = m.files.length - 1; i >= 0; i--) make(i, file: m.files[i])];
  }

  /// The emails exchanged with an address, most recent first.
  List<_Mail> _of(String address) =>
      _mails.values.where((m) => m.peer == address).toList()..sort((a, b) => b.base.compareTo(a.base));

  @override
  Future<List<ChatEntry>> chats({int limit = 200}) async {
    await refresh(insist: true);
    final last = <String, _Mail>{};
    for (final m in _mails.values) {
      final x = last[m.peer];
      if (x == null || m.base > x.base) last[m.peer] = m;
    }
    final order = last.values.toList()..sort((a, b) => b.base.compareTo(a.base));
    final shown = order.take(limit).toList();
    if (shown.any((m) => m.text == null)) await _imap((c) => _loadTexts(c, shown), timeout: _long);
    return [
      for (final a in _contacts.keys)
        if (!last.containsKey(a)) _entry(a, null),
      for (final m in shown) _entry(m.peer, m),
    ];
  }

  @override
  Future<ChatInfo> chatInfo(int chatId) async => ChatInfo(_title(_addresses[chatId] ?? ''));

  @override
  Future<List<ChatMessage>> history(int chatId, {int before = 0, int count = 60}) async {
    final address = _addresses[chatId];
    if (address == null) return const [];
    if (!_synced) await refresh(insist: true);
    final page = <_Mail>[];
    var n = 0;
    for (final m in _of(address)) {
      if (before != 0 && m.base >= before - before % maxMailParts) continue;
      page.add(m);
      n += max(1, m.files.length);
      if (n >= count) break;
    }
    if (page.any((m) => m.text == null)) await _imap((c) => _loadTexts(c, page), timeout: _long);
    return [for (final m in page) ..._messages(m)];
  }

  @override
  Future<void> markRead(int chatId, List<int> ids) async {
    final todo = <int, _Mail>{};
    for (final id in ids) {
      final m = _byBase[id - id % maxMailParts];
      if (m != null && !m.seen && !m.outgoing && m.uid != 0) todo[m.uid] = m;
    }
    if (todo.isEmpty) return;
    for (final m in todo.values) {
      m.seen = true;
    }
    try {
      await _imap((c) async {
        final folder = todo.values.first.folder; // received: always INBOX
        if (_selected != folder) await _select(c, folder);
        await c.uidMarkSeen(MessageSequence.fromIds(todo.keys.toList(), isUid: true), silent: true);
      });
    } on ServiceError {
      // not important
    }
  }

  // --- files -------------------------------------------------------------------
  Future<Directory> _cache() async =>
      _cacheForTests ?? Directory('${(await getTemporaryDirectory()).path}/fog_mail');

  static const _missing = ServiceError('unknown file', key: 'mail_file_missing');

  @override
  Future<String> downloadPath(int fileId) async {
    final index = fileId % maxMailParts;
    final m = _byBase[fileId - index];
    if (m == null || index >= m.files.length) throw _missing;
    final f = m.files[index];
    final dir = await _cache();
    final path = f.path ?? '${dir.path}/${cacheName(m.key, index, f.name)}';
    if (await File(path).exists()) return f.path = path;
    if (m.uid == 0) throw _missing;
    final download = _downloads[path] ??= _fetchFile(m, f, dir, path);
    try {
      return f.path = await download;
    } finally {
      _downloads.remove(path);
    }
  }

  Future<String> _fetchFile(_Mail m, _File f, Directory dir, String path) async {
    final data = await _imap((c) async {
      if (_selected != m.folder) await _select(c, m.folder);
      final r = await c.uidFetchMessage(m.uid, '(UID BODY.PEEK[${f.partId}])', responseTimeout: _long);
      return r.messages.firstOrNull?.getPart(f.partId)?.mimeData;
    }, timeout: _long);
    final bytes = data?.decodeBinary(f.encoding);
    if (bytes == null) throw _missing;
    await dir.create(recursive: true);
    final part = File('$path.part');
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(path); // never a half-written file
    return path;
  }

  @override
  Future<Uint8List> downloadPrefix(int fileId, int bytes) async {
    final raf = await File(await downloadPath(fileId)).open();
    try {
      return await raf.read(bytes);
    } finally {
      await raf.close();
    }
  }

  // --- sending -----------------------------------------------------------------
  @override
  Future<void> sendText(int chatId, String text) => _send(chatId, text, const []);

  @override
  Future<void> sendFiles(int chatId, List<(String, Uint8List)> files, {String caption = ''}) async {
    final clean = [for (final (n, b) in files) (safeFileName(n), b)];
    final split = splitForMail([for (final f in clean) f.$2.length], maxFilesPerMail);
    if (split == null) {
      throw const ServiceError('too big', key: 'mail_too_big', args: {'max': maxFilesPerMail ~/ (1024 * 1024)});
    }
    for (final (i, group) in split.indexed) {
      await _send(chatId, i == 0 ? caption : '', [for (final k in group) clean[k]]);
    }
  }

  Future<void> _send(int chatId, String text, List<(String, Uint8List)> files) async {
    final a = account;
    final to = _addresses[chatId];
    if (a == null || to == null) throw const ServiceError('signed out', key: 'mail_signed_out');
    final previous = _of(to).firstOrNull;
    final now = DateTime.now();
    final id = newFogId();
    final key = '$to $id';
    final references = <String>[];
    if (previous != null && previous.messageId.isNotEmpty) {
      final old = previous.references.where((r) => r != previous.messageId).toList();
      references
        ..addAll(old.skip(max(0, old.length - 9)))
        ..add(previous.messageId);
    }
    final typed = [for (final (name, bytes) in files) (name, MediaType.guessFromFileName(name), bytes)];
    final draft = MailDraft(
      from: a.address,
      fromName: a.name,
      to: to,
      // (a hidden text never gets here: only what everyone can read)
      subject: subjectFor(
          thread: previous?.subject, visible: text, pictures: typed.isNotEmpty && typed.every((f) => f.$2.isImage)),
      text: text,
      fogId: id,
      messageId: newMessageId(a.address),
      references: references,
      date: now,
      files: [for (final (name, type, bytes) in typed) (name, type.text, bytes)],
    );
    final dir = await _cache();
    if (files.isNotEmpty) await dir.create(recursive: true);
    final kept = <_File>[];
    for (final (i, (name, bytes)) in files.indexed) {
      final path = '${dir.path}/${cacheName(key, i, name)}';
      await File(path).writeAsBytes(bytes, flush: true);
      kept.add(_File(name, bytes.length, '${i + (text.isEmpty ? 1 : 2)}', 'base64', path: path)); // see buildMail
    }
    final mail = _Mail(
      key: key,
      peer: to,
      date: now,
      outgoing: true,
      fog: true,
      messageId: draft.messageId,
      references: references,
      subject: draft.subject,
      files: kept,
      text: text,
    )..pending = true;
    _register(mail, live: true);
    _messages(mail).reversed.forEach(_new.add);
    final String raw;
    try {
      raw = await _buildAside(draft);
      final smtp = await _smtp();
      try {
        await smtp
            .sendMessageText(raw, MailAddress(null, a.address), [MailAddress(null, to)])
            .timeout(const Duration(minutes: 10));
      } finally {
        unawaited(_leaveSmtp(smtp));
      }
    } catch (e) {
      _mails.remove(key);
      _byBase.remove(mail.base);
      _threads.remove(mail.messageId);
      _deleted.add((chatId, [for (final m in _messages(mail)) m.id]));
      throw _asError(e);
    }
    mail.pending = false;
    for (final m in _messages(mail)) {
      _replaced.add((m.id, m));
    }
    unawaited(_saveSent(raw, mail).catchError((Object e) => debugPrint('copy in Sent: ${e.runtimeType}')));
  }

  /// A copy in the Sent folder, unless the provider has already put one.
  Future<void> _saveSent(String raw, _Mail mail) async {
    if (_provider?.savesSent ?? false) return;
    final session = _session;
    await Future<void>.delayed(sentDelay);
    if (session != _session) return;
    await refresh(); // sets mail.uid if the copy is there
    if (mail.uid != 0 || session != _session) return;
    await _imap((c) async {
      final sent = (await _findFolders(c)).where((f) => f.sent).firstOrNull;
      if (sent == null) return;
      await c.appendMessageText(raw, targetMailboxPath: sent.path, flags: [r'\Seen'], responseTimeout: _long);
    }, timeout: _long);
  }

  @override
  void dispose() {
    _session++;
    _timer?.cancel();
    _drop();
    _new.close();
    _replaced.close();
    _deleted.close();
    super.dispose();
  }
}
