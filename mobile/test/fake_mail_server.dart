// A tiny mail server for the tests (IMAP and SMTP, on this computer only, in
// the memory of the test): just the commands Fog uses, answered as RFC 3501
// and RFC 5321 describe.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

class FakeMail {
  final int uid;
  final String raw; // one character per byte
  final Set<String> flags;
  final DateTime date;
  FakeMail(this.uid, this.raw, this.flags, this.date);
}

class FakeBox {
  int validity = 1;
  int next = 1;
  final List<FakeMail> mails = [];
  void add(String raw, {Set<String>? flags, DateTime? date}) =>
      mails.add(FakeMail(next++, raw, flags ?? {}, date ?? DateTime.now()));
}

class FakeAccount {
  final String password;
  final Map<String, FakeBox> boxes = {'INBOX': FakeBox()};
  FakeAccount(this.password);
}

class FakeMailServer {
  final Map<String, FakeAccount> accounts;
  late final ServerSocket _imap, _smtp;
  final List<Socket> _sockets = [];
  int logins = 0;

  /// Access tokens accepted (as Google does) -> address.
  final Map<String, String> tokens = {};

  FakeAccount? _byToken(String base64Text) {
    final m = RegExp('^user=(.*)\u0001auth=Bearer (.*)\u0001\u0001\$').firstMatch(utf8.decode(base64.decode(base64Text)));
    return m != null && tokens[m.group(2)] == m.group(1) ? accounts[m.group(1)] : null;
  }

  /// The provider puts the emails sent in Sent by itself (like Gmail).
  bool savesSent = false;

  FakeMailServer(this.accounts);

  int get imapPort => _imap.port;
  int get smtpPort => _smtp.port;

  Future<void> start() async {
    _imap = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _smtp = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    _imap.listen((s) => _serve(s, _ImapSession(this, s).run));
    _smtp.listen((s) => _serve(s, _SmtpSession(this, s).run));
  }

  void _serve(Socket s, Future<void> Function(_Reader) run) {
    _sockets.add(s);
    s.done.catchError((_) {});
    unawaited(run(_Reader(s)).catchError((_) {}).whenComplete(s.destroy));
  }

  /// Cuts every connection, as a lost network does.
  void cut() {
    for (final s in _sockets) {
      s.destroy();
    }
    _sockets.clear();
  }

  Future<void> stop() async {
    cut();
    await _imap.close();
    await _smtp.close();
  }

  /// An email arrives in the mailbox of `to`.
  void deliver(String to, List<String> lines) =>
      accounts[to]!.boxes['INBOX']!.add(latin1.decode(utf8.encode('${lines.join('\r\n')}\r\n')));
}

/// Reads lines and literals from a socket.
class _Reader {
  final StringBuffer _in = StringBuffer();
  String _data = '';
  bool _closed = false;
  Completer<void>? _more;

  _Reader(Socket s) {
    s.listen((b) {
      _in.write(latin1.decode(b));
      _wake();
    }, onError: (_) => _close(), onDone: _close);
  }

  void _close() {
    _closed = true;
    _wake();
  }

  void _wake() {
    _more?.complete();
    _more = null;
  }

  Future<void> _wait() async {
    if (_in.isEmpty) {
      if (_closed) throw StateError('closed');
      await (_more = Completer<void>()).future;
    }
    _data += _in.toString();
    _in.clear();
  }

  Future<String> line() async {
    while (true) {
      final i = _data.indexOf('\r\n');
      if (i >= 0) {
        final l = _data.substring(0, i);
        _data = _data.substring(i + 2);
        return l;
      }
      await _wait();
    }
  }

  Future<String> bytes(int n) async {
    while (_data.length < n) {
      await _wait();
    }
    final b = _data.substring(0, n);
    _data = _data.substring(n);
    return b;
  }
}

class _ImapSession {
  final FakeMailServer server;
  final Socket socket;
  FakeAccount? account;
  FakeBox? box;
  _ImapSession(this.server, this.socket);

  void send(String s) => socket.add(latin1.encode('$s\r\n'));

  Future<void> run(_Reader r) async {
    send('* OK ready');
    while (true) {
      // a command, its literals replaced by \u0001 marks
      final literals = <String>[];
      var text = '';
      while (true) {
        final l = await r.line();
        final m = RegExp(r'\{(\d+)\}$').firstMatch(l);
        if (m == null) {
          text += l;
          break;
        }
        send('+ go on');
        literals.add(await r.bytes(int.parse(m.group(1)!)));
        text += '${l.substring(0, m.start)}\u0001';
      }
      final i = text.indexOf(' ');
      final tag = text.substring(0, i);
      final rest = text.substring(i + 1);
      if (rest.toUpperCase() == 'LOGOUT') {
        send('* BYE bye');
        send('$tag OK bye');
        await socket.flush();
        return;
      }
      if (rest.startsWith('AUTHENTICATE XOAUTH2 ')) {
        account = server._byToken(rest.substring(21));
        if (account == null) {
          // the reason first, as Gmail does: an empty line is expected back
          send('+ ${base64.encode(utf8.encode('{"status":"400"}'))}');
          if (await r.line() != '') throw StateError('empty line expected');
          send('$tag NO [AUTHENTICATIONFAILED] Invalid credentials (Failure)');
        } else {
          server.logins++;
          send('$tag OK done');
        }
        continue;
      }
      try {
        send('$tag ${_run(rest, literals)}');
      } on String catch (e) {
        send('$tag $e');
      }
    }
  }

  List<String> _words(String s, List<String> literals) {
    var n = 0;
    return [
      for (final m in RegExp(r'"((?:[^"\\]|\\.)*)"|(\u0001)|(\([^)]*\))|(\S+)').allMatches(s))
        m.group(1) != null
            ? m.group(1)!.replaceAllMapped(RegExp(r'\\(.)'), (x) => x.group(1)!)
            : m.group(2) != null
                ? literals[n++]
                : m.group(0)!
    ];
  }

  String _run(String c, List<String> literals) {
    final name = RegExp(r'^(UID )?[A-Z]+', caseSensitive: false).firstMatch(c)!.group(0)!.toUpperCase();
    final args = c.substring(name.length).trim();
    if (name == 'CAPABILITY') {
      send('* CAPABILITY IMAP4rev1');
      return 'OK done';
    }
    if (name == 'NOOP') return 'OK done';
    if (name == 'LOGIN') {
      final w = _words(args, literals);
      final a = server.accounts[w[0]];
      if (a == null || utf8.decode(latin1.encode(w[1])) != a.password) return 'NO [AUTHENTICATIONFAILED] wrong password';
      server.logins++;
      account = a;
      return 'OK done';
    }
    final a = account;
    if (a == null) return 'BAD login first';
    switch (name) {
      case 'LIST':
        final start = _words(args, literals).first;
        for (final n in a.boxes.keys) {
          if (!n.startsWith(start)) continue;
          send('* LIST (\\HasNoChildren) "/" "$n"');
        }
        return 'OK done';
      case 'CREATE':
        a.boxes[_words(args, literals).first] = FakeBox();
        return 'OK done';
      case 'SELECT':
        final b = box = a.boxes[_words(args, literals).first];
        if (b == null) return 'NO unknown mailbox';
        send('* ${b.mails.length} EXISTS');
        send('* 0 RECENT');
        send('* FLAGS (\\Seen \\Deleted)');
        send('* OK [UIDVALIDITY ${b.validity}] .');
        send('* OK [UIDNEXT ${b.next}] .');
        return 'OK [READ-WRITE] done';
      case 'APPEND':
        final w = _words(args, literals);
        final flags = {...RegExp(r'\\\w+').allMatches(args).map((m) => m.group(0)!)};
        a.boxes[w.first]!.add(literals.last, flags: flags);
        return 'OK done';
      case 'FETCH' || 'UID FETCH':
        final i = args.indexOf(' ');
        _fetch(_range(args.substring(0, i), name == 'UID FETCH'), args.substring(i + 1));
        return 'OK done';
      case 'UID STORE':
        final w = _words(args, literals);
        for (final (_, m) in _range(w.first, true)) {
          m.flags.add(r'\Seen');
        }
        return 'OK done';
      default:
        return 'BAD unknown command $name';
    }
  }

  List<(int, FakeMail)> _range(String set, bool uid) {
    final mails = box!.mails;
    final top = mails.isEmpty ? 0 : (uid ? mails.last.uid : mails.length);
    int n(String s) => s == '*' ? top : int.parse(s);
    final ranges = [
      for (final p in set.split(','))
        () {
          final x = p.split(':').map(n).toList();
          return (x.reduce(min), x.reduce(max));
        }(),
    ];
    return [
      for (final (i, m) in mails.indexed)
        if (ranges.any((r) => (uid ? m.uid : i + 1) >= r.$1 && (uid ? m.uid : i + 1) <= r.$2)) (i + 1, m),
    ];
  }

  void _fetch(List<(int, FakeMail)> list, String what) {
    for (final (n, m) in list) {
      final out = <String>['UID ${m.uid}'];
      if (what.contains('INTERNALDATE')) {
        const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        final d = m.date.toUtc().add(const Duration(hours: 1)); // another time zone than the phone's
        String two(int v) => v.toString().padLeft(2, '0');
        out.add('INTERNALDATE "${two(d.day)}-${months[d.month - 1]}-${d.year} '
            '${two(d.hour)}:${two(d.minute)}:${two(d.second)} +0100"');
      }
      if (what.contains('FLAGS')) out.add('FLAGS (${m.flags.join(' ')})');
      if (what.contains('BODYSTRUCTURE')) out.add('BODYSTRUCTURE ${_structure(m.raw)}');
      for (final b in RegExp(r'BODY\.PEEK\[([^\]]*)\](?:<(\d+)\.(\d+)>)?').allMatches(what)) {
        final section = b.group(1)!;
        String data;
        if (section.isEmpty) {
          data = m.raw;
        } else if (section == 'HEADER') {
          data = '${_split(m.raw).$1}\r\n\r\n';
        } else if (section.startsWith('HEADER.FIELDS')) {
          final names = RegExp(r'\(([^)]*)\)').firstMatch(section)!.group(1)!.toUpperCase().split(' ');
          data = '${[for (final h in _headers(m.raw)) if (names.contains(h.$1.toUpperCase())) '${h.$1}:${h.$2}\r\n'].join()}\r\n';
        } else {
          data = _part(m.raw, section.split('.').map(int.parse).toList());
        }
        var label = 'BODY[$section]';
        if (b.group(2) != null) {
          final from = int.parse(b.group(2)!);
          label += '<$from>';
          data = data.substring(min(from, data.length), min(from + int.parse(b.group(3)!), data.length));
        }
        out.add('$label {${data.length}}\r\n$data');
      }
      send('* $n FETCH (${out.join(' ')})');
    }
  }
}

// --- the contents of an email ------------------------------------------------
(String, String) _split(String raw) {
  if (raw.startsWith('\r\n')) return ('', raw.substring(2));
  final i = raw.indexOf('\r\n\r\n');
  return i < 0 ? (raw, '') : (raw.substring(0, i), raw.substring(i + 4));
}

List<(String, String)> _headers(String raw) => [
      for (final l in _split(raw).$1.split(RegExp(r'\r\n(?![ \t])')))
        if (l.contains(':')) (l.substring(0, l.indexOf(':')), l.substring(l.indexOf(':') + 1)),
    ];

String? _header(String raw, String name) =>
    _headers(raw).where((h) => h.$1.toLowerCase() == name).firstOrNull?.$2.replaceAll(RegExp(r'\r\n[ \t]+'), ' ').trim();

(String, Map<String, String>) _value(String v) {
  final params = <String, String>{
    for (final m in RegExp(r';\s*([\w*-]+)=(?:"([^"]*)"|([^;\s]+))').allMatches(v)) m.group(1)!: m.group(2) ?? m.group(3)!,
  };
  return (v.split(';').first.trim(), params);
}

List<String>? _children(String raw) {
  final (type, params) = _value(_header(raw, 'content-type') ?? 'text/plain');
  if (!type.toLowerCase().startsWith('multipart/')) return null;
  final parts = '\r\n${_split(raw).$2}'.split('\r\n--${params['boundary']}');
  return [for (final p in parts.skip(1)) if (!p.startsWith('--')) p.substring(2)];
}

String _part(String raw, List<int> path) {
  final children = _children(raw);
  if (children == null) return _split(raw).$2;
  final child = children[path.first - 1];
  return path.length == 1 ? _split(child).$2 : _part(child, path.sublist(1));
}

String _structure(String raw) {
  String q(String? s) => s == null ? 'NIL' : '"$s"';
  String list(Map<String, String> m) =>
      m.isEmpty ? 'NIL' : '(${[for (final e in m.entries) '${q(e.key.toUpperCase())} ${q(e.value)}'].join(' ')})';
  final (type, params) = _value(_header(raw, 'content-type') ?? 'text/plain');
  final [top, sub] = type.split('/');
  final d = _header(raw, 'content-disposition');
  final disposition = d == null ? 'NIL' : '(${q(_value(d).$1.toUpperCase())} ${list(_value(d).$2)})';
  final children = _children(raw);
  if (children != null) {
    return '(${children.map(_structure).join()} ${q(sub.toUpperCase())} ${list(params)} $disposition NIL)';
  }
  final body = _split(raw).$2;
  final text = top.toLowerCase() == 'text';
  return '(${q(top.toUpperCase())} ${q(sub.toUpperCase())} ${list(params)} NIL NIL '
      '${q((_header(raw, 'content-transfer-encoding') ?? '7BIT').toUpperCase())} ${body.length}'
      '${text ? ' ${'\r\n'.allMatches(body).length}' : ''} NIL $disposition NIL NIL)';
}

class _SmtpSession {
  final FakeMailServer server;
  final Socket socket;
  _SmtpSession(this.server, this.socket);

  void send(String s) => socket.add(latin1.encode('$s\r\n'));

  Future<void> run(_Reader r) async {
    send('220 ready');
    FakeAccount? account;
    final to = <String>[];
    while (true) {
      final l = await r.line();
      final c = l.toUpperCase();
      if (c.startsWith('EHLO')) {
        send('250-fake');
        send('250 AUTH PLAIN LOGIN XOAUTH2');
      } else if (c.startsWith('AUTH PLAIN ')) {
        final p = utf8.decode(base64.decode(l.substring(11))).split('\u0000');
        final a = server.accounts[p[1]];
        account = a != null && a.password == p[2] ? a : null;
        send(account == null ? '535 wrong password' : '235 ok');
      } else if (c == 'AUTH XOAUTH2') {
        send('334 ');
        account = server._byToken(await r.line());
        if (account == null) {
          send('334 ${base64.encode(utf8.encode('{"status":"400"}'))}');
          await r.line();
          send('535-5.7.8 Username and Password not accepted.');
          send('535 5.7.8 see the help');
        } else {
          send('235 ok');
        }
      } else if (account == null) {
        send('530 authenticate first');
      } else if (c.startsWith('MAIL FROM')) {
        to.clear();
        send('250 ok');
      } else if (c.startsWith('RCPT TO')) {
        final a = RegExp('<(.*)>').firstMatch(l)!.group(1)!;
        if (server.accounts.containsKey(a)) {
          to.add(a);
          send('250 ok');
        } else {
          send('550 no such user');
        }
      } else if (c == 'DATA') {
        send('354 go on');
        final lines = <String>[];
        for (var x = await r.line(); x != '.'; x = await r.line()) {
          lines.add(x.startsWith('.') ? x.substring(1) : x);
        }
        final raw = '${lines.join('\r\n')}\r\n';
        for (final a in to) {
          server.accounts[a]!.boxes['INBOX']!.add('Received: by fake\r\n$raw');
        }
        if (server.savesSent) (account.boxes['Sent'] ??= FakeBox()).add(raw, flags: {r'\Seen'});
        send('250 ok');
      } else if (c == 'QUIT') {
        send('221 bye');
        await socket.flush();
        return;
      } else {
        send('500 unknown command');
      }
    }
  }
}
