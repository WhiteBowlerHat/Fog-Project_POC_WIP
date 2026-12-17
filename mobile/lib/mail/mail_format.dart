// The rules of Hermes over email, without any network: the marker of Fog's
// emails, the check of the sender, replies cleaned of their quotes, the
// servers of the known providers.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/digests/sha256.dart';

// --- marker --------------------------------------------------------------------
/// Invisible header of the emails sent by Fog: "1", then a random id that also
/// recognizes the copy of an email in the Sent folder.
const fogHeader = 'X-Fog';

String newFogId() {
  final r = Random.secure();
  return base64Url.encode(List<int>.generate(12, (_) => r.nextInt(256)));
}

String fogHeaderValue(String id) => '1 $id';

/// The id in a Fog header, or null when the email is not from Fog.
String? parseFogHeader(String? value) =>
    value == null ? null : RegExp(r'^\s*\d{1,3}\s+([A-Za-z0-9_-]{8,64})\s*$').firstMatch(value)?.group(1);

/// The identifiers (between angle brackets) of a Message-ID, In-Reply-To or References header.
List<String> messageIds(String? value) =>
    [for (final m in RegExp(r'<[^<>\s]{1,512}>').allMatches(value ?? '')) m.group(0)!];

// --- addresses and numbers -------------------------------------------------------
final _address = RegExp(r"^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]{1,64}@[A-Za-z0-9](?:[A-Za-z0-9.-]{0,250}[A-Za-z0-9])?$");

/// The address in lower case, or null if it is not one.
String? normalAddress(String? raw) {
  final s = (raw ?? '').trim().toLowerCase();
  return _address.hasMatch(s) && s.split('@').last.contains('.') && !s.contains('..') ? s : null;
}

String domainOf(String address) => address.substring(address.lastIndexOf('@') + 1).toLowerCase();

Uint8List _sha(String s) => SHA256Digest().process(Uint8List.fromList(utf8.encode(s)));

/// Chat numbers of emails start here, far above Telegram's: the keys of both
/// live side by side.
const mailChatBase = 1 << 60;

bool isMailChat(int chatId) => chatId >= mailChatBase;

/// The chat with an address: always the same number on this phone.
int mailChatId(String address) {
  var v = 0;
  for (final b in _sha('fog-mail:${address.toLowerCase()}').take(8)) {
    v = (v << 8) | b;
  }
  return mailChatBase | (v & (mailChatBase - 1) >> 1);
}

/// Number of an email, in order of date, then of arrival (`uid`); its low byte
/// is free (0) for the attachments, at most [maxMailParts].
int mailMessageId(DateTime date, int uid) =>
    ((date.millisecondsSinceEpoch ~/ 1000) << 24) | ((uid & 0xffff) << 8);

const maxMailParts = 256;

/// Name of a file kept on the phone for an attachment.
String cacheName(String key, int index, String fileName) {
  final ext = RegExp(r'\.([A-Za-z0-9]{1,8})$').firstMatch(fileName)?.group(1)?.toLowerCase();
  final h = _sha('$key|$index').take(16).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return ext == null ? h : '$h.$ext';
}

/// A received file name, without anything that could be a path or a control character.
String safeFileName(String? raw) {
  final s = (raw ?? '').replaceAll(RegExp(r'[\x00-\x1f\x7f/\\:*?"<>|\u202a-\u202e\u2066-\u2069]'), '_').trim();
  if (s.isEmpty || RegExp(r'^\.+$').hasMatch(s)) return 'file';
  return s.length <= 120 ? s : s.substring(s.length - 120);
}

// --- sender --------------------------------------------------------------------
enum SenderCheck {
  verified, // the provider confirmed the domain of the sender
  failed, // the provider says the sender is forged
  unknown, // nothing said
}

class _Result {
  final String method, value;
  final Map<String, String> props; // header.d, smtp.mailfrom...
  _Result(this.method, this.value, this.props);
}

/// Checks the sender's address with the Authentication-Results headers written
/// by the user's own provider (top to bottom), the only ones that count: the
/// sender can write others. [trusted]: domains of the provider's servers.
SenderCheck checkSender(List<String> headers, String from, List<String> trusted) {
  final domain = domainOf(from);
  final first = <String, List<_Result>>{}; // method -> results of the first header giving it
  for (final raw in headers) {
    final h = _withoutComments(raw);
    final parts = h.split(';');
    final server = parts.first.trim().split(RegExp(r'\s+')).first.toLowerCase();
    if (!trusted.any((d) => server == d || server.endsWith('.$d'))) continue;
    final here = <String, List<_Result>>{};
    for (final p in parts.skip(1)) {
      final r = _result(p);
      if (r != null) (here[r.method] ??= []).add(r);
    }
    here.forEach((k, v) => first.putIfAbsent(k, () => v));
  }
  bool aligned(String? d) {
    final s = (d ?? '').toLowerCase().split('@').last;
    return s.contains('.') && (domain == s || domain.endsWith('.$s'));
  }

  final dmarc = first['dmarc'];
  if (dmarc != null) {
    if (dmarc.any((r) => r.value == 'fail')) return SenderCheck.failed;
    if (dmarc.any((r) => r.value == 'pass' && (r.props['header.from'] ?? domain).toLowerCase() == domain)) {
      return SenderCheck.verified;
    }
  }
  final ok = (first['dkim'] ?? const []).any((r) =>
          r.value == 'pass' && (aligned(r.props['header.d']) || aligned(r.props['header.i']))) ||
      (first['spf'] ?? const []).any((r) => r.value == 'pass' && aligned(r.props['smtp.mailfrom']));
  return ok ? SenderCheck.verified : SenderCheck.unknown;
}

_Result? _result(String part) {
  final tokens = part.trim().split(RegExp(r'\s+'));
  final m = RegExp(r'^([a-z0-9-]+)(?:/\d+)?=([a-z]+)$', caseSensitive: false).firstMatch(tokens.first);
  if (m == null) return null;
  final props = <String, String>{};
  for (final t in tokens.skip(1)) {
    final i = t.indexOf('=');
    if (i > 0) props.putIfAbsent(t.substring(0, i).toLowerCase(), () => t.substring(i + 1).replaceAll('"', ''));
  }
  return _Result(m.group(1)!.toLowerCase(), m.group(2)!.toLowerCase(), props);
}

/// Removes the (comments), possibly nested; what is between quotes is not
/// looked into: a ";" or "(" there must not create a result.
String _withoutComments(String s) {
  final out = StringBuffer();
  var depth = 0;
  var quoted = false;
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (c == r'\' && (quoted || depth > 0)) {
      i++;
    } else if (depth == 0 && c == '"') {
      quoted = !quoted;
    } else if (quoted) {
      out.write(RegExp(r'[A-Za-z0-9.@_+-]').hasMatch(c) ? c : '_');
    } else if (c == '(') {
      depth++;
    } else if (c == ')') {
      if (depth > 0) depth--;
    } else if (depth == 0) {
      out.write(c);
    }
  }
  return out.toString();
}

// --- texts ---------------------------------------------------------------------
/// The text of a reply written in an ordinary mail app, without the quoted
/// message and the signature.
String stripQuoted(String text) {
  final lines = text.replaceAll('\r\n', '\n').split('\n');
  final wrote = RegExp(r'^(On|Le|Am|El|Il)\b.{4,300}(wrote|a écrit|schrieb|escribió|ha scritto)\s*:\s*$');
  final separator = RegExp(
      r"^(-{2,}\s*(Original Message|Message d'origine|Message original|Forwarded message|Message transféré).*|_{10,}\s*)$",
      caseSensitive: false);
  var end = lines.length;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i].replaceAll('\u00a0', ' ').trim();
    // "On ... wrote:" is often folded over two or three lines
    final joined = lines.sublist(i, min(i + 3, lines.length)).map((x) => x.trim()).join(' ').replaceAll('\u00a0', ' ');
    final two = lines.sublist(i, min(i + 2, lines.length)).map((x) => x.trim()).join(' ').replaceAll('\u00a0', ' ');
    final header = RegExp(r'^(From|De|Von)\s*:\s*\S').hasMatch(l) &&
        lines.skip(i + 1).take(4).any((x) => RegExp(r'^\s*(Sent|Envoyé|Date|Subject|Objet|To|À)\s*:', unicode: true).hasMatch(x));
    if (l == '--' || separator.hasMatch(l) || header || [l, two, joined].any(wrote.hasMatch)) {
      end = i;
      break;
    }
  }
  return lines.take(end).where((l) => !l.startsWith('>')).join('\n').trim();
}

/// The text of an HTML email, without its quoted part.
String htmlToText(String html) {
  var s = html.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  s = s.replaceAll(RegExp(r'<(script|style|head|title)\b.*?</\1\s*>', dotAll: true, caseSensitive: false), '');
  // the quoted message: a blockquote, or Gmail's and Yahoo's own blocks
  final quote = RegExp(r'''<(blockquote\b|div[^>]*(gmail_quote|yahoo_quoted|divRplyFwdMsg|moz-cite-prefix))''', caseSensitive: false)
      .firstMatch(s);
  if (quote != null) s = s.substring(0, quote.start);
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  s = s.replaceAll(RegExp(r'<br\s*/?>|</(p|div|tr|li|h[1-6])\s*>', caseSensitive: false), '\n');
  s = s.replaceAll(RegExp(r'<[^>]*>'), '');
  const entities = {'nbsp': ' ', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'amp': '&', 'eacute': 'é',
      'egrave': 'è', 'agrave': 'à', 'ccedil': 'ç', 'ecirc': 'ê', 'ocirc': 'ô', 'ucirc': 'û', 'icirc': 'î', 'rsquo': '’'};
  s = s.replaceAllMapped(RegExp(r'&(#x?[0-9A-Fa-f]{1,6}|[A-Za-z]{2,8});'), (m) {
    final e = m.group(1)!;
    if (!e.startsWith('#')) return entities[e] ?? m.group(0)!;
    final hex = e[1].toLowerCase() == 'x';
    final code = int.tryParse(e.substring(hex ? 2 : 1), radix: hex ? 16 : 10) ?? 0;
    return code >= 32 && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff) || code == 10 ? String.fromCharCode(code) : '';
  });
  return s.split('\n').map((l) => l.trim()).join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// Subject of an email: the thread's one, otherwise the start of the message.
/// `visible` is only ever the text everyone can read, never a hidden one.
String subjectFor({String? thread, String visible = '', bool pictures = false}) {
  final t = (thread ?? '').replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ').trim();
  if (t.isNotEmpty) {
    final bare = t.replaceFirst(RegExp(r'^((re|ré|fw|fwd|tr|aw)\s*:\s*)+', caseSensitive: false), '');
    return 'Re: ${bare.isEmpty ? t : bare}';
  }
  final line = visible.split('\n').map((l) => l.replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ').trim())
      .firstWhere((l) => l.isNotEmpty, orElse: () => '');
  if (line.isEmpty) return pictures ? 'Photos' : 'Message';
  final runes = line.runes.toList();
  return runes.length <= 60 ? line : '${String.fromCharCodes(runes.take(57))}...';
}

/// Shares files between emails of at most `limit` bytes, in order; null when
/// one of them is too big alone.
List<List<int>>? splitForMail(List<int> sizes, int limit) {
  final out = <List<int>>[];
  var sum = 0;
  for (var i = 0; i < sizes.length; i++) {
    if (sizes[i] > limit) return null;
    if (out.isEmpty || sum + sizes[i] > limit || out.last.length >= maxMailParts - 1) {
      out.add([]);
      sum = 0;
    }
    out.last.add(i);
    sum += sizes[i];
  }
  return out;
}

// --- writing an email ------------------------------------------------------------
/// An email to send.
class MailDraft {
  final String from, fromName, to, subject, text, fogId, messageId;
  final List<String> references; // the thread, the email answered last
  final DateTime date;
  final List<(String, String, Uint8List)> files; // name, MIME type, contents
  const MailDraft({
    required this.from,
    this.fromName = '',
    required this.to,
    required this.subject,
    required this.text,
    required this.fogId,
    required this.messageId,
    this.references = const [],
    required this.date,
    this.files = const [],
  });
}

String newMessageId(String address) {
  final r = Random.secure();
  final id = base64Url.encode(List<int>.generate(18, (_) => r.nextInt(256)));
  return '<$id@${domainOf(address)}>';
}

/// A header text: as it is in plain ASCII, otherwise in encoded words
/// (RFC 2047) of 75 characters at most, one per line.
String encodedHeader(String text) {
  final clean = text.replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ').trim();
  if (clean.length <= 60 && RegExp(r'^[\x20-\x7e]*$').hasMatch(clean) && !clean.contains('=?')) return clean;
  final words = <String>[];
  var part = <int>[];
  void flush() {
    if (part.isNotEmpty) words.add('=?UTF-8?B?${base64.encode(part)}?=');
    part = [];
  }

  for (final r in clean.runes) {
    final bytes = utf8.encode(String.fromCharCode(r));
    if (part.length + bytes.length > 39) flush();
    part.addAll(bytes);
  }
  flush();
  return words.join('\r\n ');
}

/// The same between quotes (names of people and files).
String _quoted(String text) {
  final e = encodedHeader(text);
  return e.startsWith('=?') ? e : '"${e.replaceAllMapped(RegExp(r'["\\]'), (m) => '\\${m[0]}')}"';
}

String _mailDate(DateTime d) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final u = d.toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${days[u.weekday - 1]}, ${u.day} ${months[u.month - 1]} ${u.year} '
      '${two(u.hour)}:${two(u.minute)}:${two(u.second)} +0000';
}

/// The email itself, only in ASCII: the text and the files are in base64, so
/// they arrive exactly as they were, whatever the servers on the way.
String buildMail(MailDraft d) {
  final out = StringBuffer();
  void line(String s) => out.write('$s\r\n');
  void body(List<int> bytes) {
    final b = base64.encode(bytes);
    for (var i = 0; i < b.length; i += 76) {
      line(b.substring(i, min(i + 76, b.length)));
    }
  }

  void text() {
    line('Content-Type: text/plain; charset=UTF-8');
    line('Content-Transfer-Encoding: base64');
    line('');
    body(utf8.encode(d.text.replaceAll('\r\n', '\n').replaceAll('\n', '\r\n')));
  }

  line('From: ${d.fromName.trim().isEmpty ? d.from : '${_quoted(d.fromName)} <${d.from}>'}');
  line('To: ${d.to}');
  line('Subject: ${encodedHeader(d.subject)}');
  line('Date: ${_mailDate(d.date)}');
  line('Message-ID: ${d.messageId}');
  if (d.references.isNotEmpty) {
    line('In-Reply-To: ${d.references.last}');
    line('References: ${d.references.join('\r\n ')}');
  }
  line('$fogHeader: ${fogHeaderValue(d.fogId)}');
  line('MIME-Version: 1.0');
  if (d.files.isEmpty) {
    text();
    return out.toString();
  }
  final boundary = 'b_${newFogId()}';
  line('Content-Type: multipart/mixed; boundary="$boundary"');
  line('');
  if (d.text.isNotEmpty) {
    line('--$boundary');
    text();
  }
  for (final (name, type, bytes) in d.files) {
    // (encoded names between quotes: not the standard, but what every mail app reads)
    final e = encodedHeader(name);
    final quoted = e.startsWith('=?') ? '"$e"' : _quoted(name);
    line('--$boundary');
    line('Content-Type: $type;\r\n name=$quoted');
    line('Content-Disposition: attachment;\r\n filename=$quoted');
    line('Content-Transfer-Encoding: base64');
    line('');
    body(bytes);
  }
  line('--$boundary--');
  return out.toString();
}

// --- providers -------------------------------------------------------------------
class MailServers {
  final String imapHost, smtpHost;
  final int imapPort, smtpPort;

  /// SMTP: encrypted after a first plain line (port 587) rather than from the start.
  final bool smtpStartTls;
  const MailServers(this.imapHost, this.smtpHost,
      {this.imapPort = 993, this.smtpPort = 465, this.smtpStartTls = false});
}

class MailProvider {
  final String name;
  final RegExp domains;
  final MailServers? servers; // null: cannot be used by Fog
  final String? helpKey; // how to get a password for Fog (Strings)
  final String? helpUrl;

  /// Writes Authentication-Results on every email received.
  final bool checksSender;

  /// Puts the emails sent in the Sent folder by itself.
  final bool savesSent;

  /// IMAP wants the part before the @.
  final bool localLogin;
  const MailProvider(this.name, this.domains, this.servers,
      {this.helpKey, this.helpUrl, this.checksSender = false, this.savesSent = false, this.localLogin = false});
}

RegExp _d(String p) => RegExp('^(?:$p)\$');

final mailProviders = <MailProvider>[
  MailProvider('Gmail', _d(r'gmail\.com|googlemail\.com'), const MailServers('imap.gmail.com', 'smtp.gmail.com'),
      helpKey: 'mail_help_gmail', helpUrl: 'https://myaccount.google.com/apppasswords', checksSender: true, savesSent: true),
  MailProvider('Orange', _d(r'orange\.fr|wanadoo\.fr'), const MailServers('imap.orange.fr', 'smtp.orange.fr'),
      helpKey: 'mail_help_orange'),
  MailProvider('Free', _d(r'free\.fr'), const MailServers('imap.free.fr', 'smtp.free.fr')),
  MailProvider('La Poste', _d(r'laposte\.net'), const MailServers('imap.laposte.net', 'smtp.laposte.net')),
  MailProvider('SFR', _d(r'sfr\.fr|neuf\.fr'), const MailServers('imap.sfr.fr', 'smtp.sfr.fr')),
  MailProvider('iCloud', _d(r'icloud\.com|me\.com|mac\.com'),
      const MailServers('imap.mail.me.com', 'smtp.mail.me.com', smtpPort: 587, smtpStartTls: true),
      helpKey: 'mail_help_icloud', helpUrl: 'https://account.apple.com', checksSender: true, localLogin: true),
  MailProvider('Yahoo', _d(r'yahoo\.(?:com|[a-z]{2}|co\.[a-z]{2}|com\.[a-z]{2})|ymail\.com|rocketmail\.com'),
      const MailServers('imap.mail.yahoo.com', 'smtp.mail.yahoo.com'),
      helpKey: 'mail_help_yahoo', helpUrl: 'https://login.yahoo.com/account/security', checksSender: true),
  MailProvider('GMX', _d(r'gmx\.(?:net|de|at|ch)'), const MailServers('imap.gmx.net', 'mail.gmx.net'),
      helpKey: 'mail_help_gmx', checksSender: true),
  MailProvider('GMX', _d(r'gmx\.(?:com|us|fr|co\.uk)'), const MailServers('imap.gmx.com', 'mail.gmx.com'),
      helpKey: 'mail_help_gmx', checksSender: true),
  // these do not let other apps sign in with a password
  MailProvider('Microsoft', _d(r'(?:outlook|hotmail|live)\.[a-z.]{2,6}|msn\.com'), null),
  MailProvider('Proton', _d(r'proton\.me|protonmail\.com|pm\.me'), null),
  MailProvider('Tuta', _d(r'tutanota\.(?:com|de)|tutamail\.com|tuta\.(?:com|io)|keemail\.me'), null),
];

MailProvider? providerFor(String address) {
  final d = domainOf(address);
  return mailProviders.where((p) => p.domains.hasMatch(d)).firstOrNull;
}

/// The domains whose servers may speak for the user's provider.
List<String> trustedServers(MailProvider? provider) => switch (provider?.name) {
      'Gmail' => const ['mx.google.com'],
      'iCloud' => const ['icloud.com'],
      'Yahoo' => const ['yahoo.com'],
      'GMX' => const ['gmx.net', 'gmx.com'],
      _ => const [],
    };

/// A custom domain whose mail is kept by a known provider (Gmail for companies).
MailProvider? providerOfHost(String imapHost) =>
    mailProviders.where((p) => p.servers?.imapHost == imapHost.toLowerCase()).firstOrNull;
