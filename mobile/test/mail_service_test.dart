// Hermes over email, from end to end, with the small mail server of
// fake_mail_server.dart: two accounts writing to each other.
import 'dart:io';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart' show MimeMessage;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:fog_mobile/mail/google_auth.dart';
import 'package:fog_mobile/mail/mail_format.dart';
import 'package:fog_mobile/mail/mail_service.dart';
import 'package:fog_mobile/messaging/chat_service.dart';
import 'package:fog_mobile/telegram/fog_store.dart';
import 'package:fog_mobile/telegram/secret_detector.dart';
import 'package:fog_mobile/ui/engine_runner.dart';

import 'fake_mail_server.dart';

late FakeMailServer _server;
MailServers get _servers =>
    MailServers('127.0.0.1', '127.0.0.1', imapPort: _server.imapPort, smtpPort: _server.smtpPort);
MailAccount get _alice =>
    MailAccount(address: 'alice@test.local', name: 'Alice É.', password: 'pw "a" é', servers: _servers);
MailAccount get _bob => MailAccount(address: 'bob@test.local', name: 'Bob', password: 'pw-b', servers: _servers);
final _aliceChat = mailChatId('alice@test.local'), _bobChat = mailChatId('bob@test.local');

late Directory _tmp;

/// Google, as seen by Fog: gives tokens that the mail server accepts or not.
class _Google extends GoogleAuth {
  String? next = 'token 1'; // null: wants the user to sign in again
  String chosen = 'alice@test.local';
  final dropped = <String>[], forgotten = <String>[];
  @override
  Future<String?> choose([String? address]) async => chosen;
  @override
  Future<String?> token(String address) async => next;
  @override
  Future<void> drop(String token) async {
    dropped.add(token);
    if (next == token) next = 'token ${dropped.length + 1}';
  }

  @override
  Future<void> forget(String address) async => forgotten.add(address);
}

Future<MailService> _open(MailAccount a, String cache) async {
  final s = MailService(
      plainForTests: true, cacheDir: Directory('${_tmp.path}/$cache'), sentDelay: const Duration(milliseconds: 50));
  await s.signIn(a);
  await s.chats();
  addTearDown(s.dispose);
  return s;
}

/// An email from any mail app, or from a forger.
void _raw(String to, List<String> lines) => _server.deliver(to, lines);

Uint8List _noise(int w, int h, int seed) {
  final im = img.Image(width: w, height: h);
  var v = seed;
  for (final p in im) {
    v = (v * 1103515245 + 12345) & 0x7fffffff;
    p.setRgb(v >> 8 & 255, v >> 12 & 255, v >> 16 & 255);
  }
  return img.encodePng(im);
}

void main() {
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    _tmp = await Directory.systemTemp.createTemp('fog_mail_test');
    _server = FakeMailServer({
      'alice@test.local': FakeAccount('pw "a" é'),
      'bob@test.local': FakeAccount('pw-b'),
    });
    await _server.start();
    addTearDown(() => _server.stop());
  });
  tearDown(() => _tmp.delete(recursive: true));

  test('signed in with Google: tokens renewed, access lost and given again', () async {
    final google = _Google();
    final s = MailService(
        plainForTests: true,
        cacheDir: Directory('${_tmp.path}/g'),
        sentDelay: const Duration(milliseconds: 50),
        google: google,
        gmailForTests: _servers);
    addTearDown(s.dispose);
    // no access given to the mailbox: refused, and Google will ask again
    await expectLater(s.signInWithGoogle(), throwsA(isA<ServiceError>().having((e) => e.key, 'key', 'mail_google_refused')));
    expect(google.dropped, ['token 1', 'token 2']);
    expect(google.forgotten, ['alice@test.local']);
    expect(s.account, isNull);

    _server.tokens['token 3'] = 'alice@test.local';
    expect(await s.signInWithGoogle(name: 'Alice'), isTrue);
    expect(s.googleLost, isFalse);
    final saved = MailAccount.decode(await const FlutterSecureStorage().read(key: 'mail_account'))!;
    expect((saved.address, saved.google, saved.password), ('alice@test.local', true, ''));
    expect(MailAccount.decode(_bob.encode())!.google, isFalse); // the accounts already saved
    await s.chats();
    await s.addContact(_bob.address, '');
    await s.sendText(_bobChat, 'one');

    // the token has expired: a new one, unseen by the user
    _server.tokens
      ..clear()
      ..['token 4'] = 'alice@test.local';
    _server.cut();
    await s.sendText(_bobChat, 'two');
    await s.refresh();
    expect(google.dropped.last, 'token 3');
    expect(_server.accounts['bob@test.local']!.boxes['INBOX']!.mails, hasLength(2));

    // Google wants the user back
    google.next = null;
    _server.cut();
    await expectLater(s.chats(), throwsA(isA<ServiceError>().having((e) => e.key, 'key', 'mail_google_again')));
    expect(s.googleLost, isTrue);
    google.chosen = 'bob@test.local';
    await expectLater(s.reconnectGoogle(), throwsA(isA<ServiceError>().having((e) => e.key, 'key', 'mail_google_other')));
    google
      ..chosen = 'alice@test.local'
      ..next = 'token 4';
    expect(await s.reconnectGoogle(), isTrue);
    expect(s.googleLost, isFalse);
    expect((await s.history(_bobChat)).map((m) => m.text), ['two', 'one']);

    await s.signOut();
    expect(google.forgotten, hasLength(2));
    expect(await const FlutterSecureStorage().read(key: 'mail_account'), isNull);
  });

  test('a conversation in clear, both ways', () async {
    final a = await _open(_alice, 'a'), b = await _open(_bob, 'b');
    expect(await a.chats(), isEmpty);
    await a.addContact(_bob.address, '');
    final echo = <ChatMessage>[], replaced = <(int, ChatMessage)>[], atBob = <ChatMessage>[];
    a.newMessages.listen(echo.add);
    a.replacedMessages.listen(replaced.add);
    b.newMessages.listen(atBob.add);

    const text = 'Salut Bob, ça va ? 😀\n.\n> un point seul, et "From " :\nFrom here\n\nfin';
    await a.sendText(_bobChat, text);
    await pumpEventQueue();
    expect(echo.single.pending, isTrue);
    expect(replaced.single.$1, echo.single.id);
    expect(replaced.single.$2.pending, isFalse);

    await b.refresh();
    await pumpEventQueue();
    expect(atBob.single.text, text);
    expect(atBob.single.chatId, _aliceChat);
    expect(atBob.single.outgoing, isFalse);
    expect(atBob.single.warning, 'mail_sender_unknown'); // nothing proves the sender here
    final list = await b.chats();
    expect(list.single.title, 'Alice É.');
    expect(list.single.subtitle, _alice.address);

    await Future<void>.delayed(const Duration(milliseconds: 1100)); // the server counts in seconds
    await b.sendText(_aliceChat, 'Oui !');
    await a.refresh();
    await pumpEventQueue();
    expect([for (final m in await a.history(_bobChat)) (m.outgoing, m.text)], [(false, 'Oui !'), (true, text)]);

    // both were copied in Sent: a new phone finds the whole conversation, once
    await Future<void>.delayed(const Duration(seconds: 1));
    final again = await _open(_alice, 'a2');
    expect((await again.chats()).single.title, 'Bob');
    expect([for (final m in await again.history(_bobChat)) (m.outgoing, m.text)], [(false, 'Oui !'), (true, text)]);
    await a.refresh();
    expect(await a.history(_bobChat), hasLength(2)); // the copy is not a second message
  });

  test('files, exact and in order', () async {
    final a = await _open(_alice, 'a'), b = await _open(_bob, 'b');
    await a.addContact(_bob.address, 'Bob');
    final files = [
      ('été 1.png', _noise(300, 200, 1)),
      ('données.bin', Uint8List.fromList(List.generate(100000, (i) => i * 7 & 255))),
      ('c.png', _noise(50, 40, 2)),
    ];
    final atBob = <ChatMessage>[];
    b.newMessages.listen(atBob.add);
    await a.sendFiles(_bobChat, files, caption: 'Trois fichiers');
    await b.refresh();
    await pumpEventQueue();
    expect([for (final m in atBob) m.fileName], [for (final f in files) f.$1]);
    expect(atBob.first.text, 'Trois fichiers');
    expect({for (final m in atBob) m.albumId}, hasLength(1));
    for (final (i, m) in atBob.indexed) {
      expect(await File(await b.downloadPath(m.fileId)).readAsBytes(), files[i].$2, reason: m.fileName);
      expect((m.size - files[i].$2.length).abs(), lessThan(files[i].$2.length * 0.05 + 10));
    }
    // the sender's own files, read again from Sent on a new phone
    await Future<void>.delayed(const Duration(seconds: 1));
    final again = await _open(_alice, 'a2');
    final mine = (await again.history(_bobChat)).reversed.toList();
    expect(await File(await again.downloadPath(mine[1].fileId)).readAsBytes(), files[1].$2);
    // and on the same phone once the temporary folder was emptied
    final here = (await a.history(_bobChat)).reversed.toList();
    await a.refresh();
    await Directory('${_tmp.path}/a').delete(recursive: true);
    expect(await File(await a.downloadPath(here[0].fileId)).readAsBytes(), files[0].$2);
  });

  test('a secret spread over several emails is found', () async {
    final a = await _open(_alice, 'a'), b = await _open(_bob, 'b');
    await a.addContact(_bob.address, 'Bob');
    await ChatKeys.set(_aliceChat, const ChatKey(KeyMode.password, 'the shared key'));
    final secrets = SecretDetector(b);
    addTearDown(secrets.dispose);
    final found = <SecretFound>[];
    secrets.found.listen(found.add);
    final r = await runEngineQuietly({
      'op': 'hide',
      'key': 'the shared key',
      'fileName': textMessageName,
      'data': encodeText('Rendez-vous à 18 h'),
      'images': [for (var i = 0; i < 2; i++) ['$i.png', _noise(200, 200, i + 5)]],
      'storeNonce': true,
      'extensions': ['.png'],
    });
    final images = [for (final (i, e) in (r['images'] as List).indexed) ('IMG_$i.png', e[1] as Uint8List)];
    // in two emails, as when the images are big
    await a.sendFiles(_bobChat, [images[0]], caption: 'La plage');
    await a.sendFiles(_bobChat, [images[1]]);
    await b.refresh();
    for (var i = 0; i < 100 && found.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final last = (await b.history(_aliceChat)).first;
    await secrets.learn(await b.history(_aliceChat));
    final reveal = await secrets.check(last);
    expect(reveal.status, SecretStatus.secret);
    expect(reveal.text, 'Rendez-vous à 18 h');
    expect(reveal.ids, hasLength(2));
    expect(found, isNotEmpty);
  });

  test('only Fog emails, and the replies to them, are shown', () async {
    final a = await _open(_alice, 'a');
    await a.addContact(_bob.address, 'Bob');
    await a.sendText(_bobChat, 'On se voit demain ?');
    await Future<void>.delayed(const Duration(seconds: 1));
    final copy = MimeMessage.parseFromText(_server.accounts['alice@test.local']!.boxes['Sent']!.mails.single.raw);
    final id = copy.getHeaderValue('message-id')!;
    expect(copy.decodeSubject(), 'On se voit demain ?');
    expect(copy.getHeaderValue('x-fog'), isNotNull);
    expect(copy.renderMessage().contains('enough'), isFalse); // nothing names the library

    void mail(String from, List<String> more, List<String> body) => _raw(_alice.address, [
          'From: $from',
          'To: alice@test.local',
          'Subject: Re: On se voit demain ?',
          'Message-ID: <${from.hashCode}.${more.length}@x>',
          'MIME-Version: 1.0',
          ...more,
          '',
          ...body,
        ]);
    const plain = 'Content-Type: text/plain; charset=utf-8';
    mail('Bob <bob@test.local>', [plain], ['Un email ordinaire']); // not a reply
    mail('Eve <eve@test.local>', [plain, 'In-Reply-To: $id'], ['Je ne te connais pas']); // not a contact
    mail('Bob <bob@test.local>', [
      'Authentication-Results: mx.test; dmarc=pass header.from=test.local',
      'In-Reply-To: $id',
      'References: $id',
      'Content-Type: text/html; charset=iso-8859-1',
      'Content-Transfer-Encoding: quoted-printable',
    ], ['<p>Oui, =E0 demain</p><div class=3D"gmail_quote">On se voit demain ?</div>']);
    await a.refresh();
    final chats = await a.chats();
    expect(chats, hasLength(1));
    final h = await a.history(_bobChat);
    expect(h.map((m) => m.text), ['Oui, à demain', 'On se voit demain ?']);
    expect(h.first.warning, isNull); // checked by the provider
  });

  test('a forged sender is reported', () async {
    final a = await _open(_alice, 'a');
    void forged(String from, String id, String results) => _raw(_alice.address, [
          'Authentication-Results: $results',
          'From: "Bob" <$from>',
          'To: alice@test.local',
          'Subject: x',
          'X-Fog: 1 $id',
          'Content-Type: text/plain',
          '',
          'Donne-moi le code',
        ]);
    forged('bob@test.local', 'AAAAAAAAAAAAAAAA', 'mx.test; dmarc=fail header.from=test.local');
    forged('bob@test.local', 'BBBBBBBBBBBBBBBB', 'evil.com; dmarc=pass header.from=test.local');
    await a.refresh();
    final chat = (await a.chats()).single;
    expect(chat.title, 'Bob'); // given by the second one only
    final h = await a.history(_bobChat);
    expect({for (final m in h) m.warning}, {forgedSender, 'mail_sender_unknown'});
  });

  test('emails before the sign-in, and a mailbox with many others', () async {
    for (var i = 0; i < 30; i++) {
      _raw(_bob.address, ['From: news$i@test.local', 'To: bob@test.local', 'Subject: News $i', '', 'Text']);
    }
    final a = await _open(_alice, 'a');
    await a.addContact(_bob.address, 'Bob');
    for (var i = 0; i < 5; i++) {
      await a.sendText(_bobChat, 'm$i');
    }
    final b = await _open(_bob, 'b');
    expect((await b.chats()).single.last!.text, 'm4');
    expect((await b.history(_aliceChat)).map((m) => m.text), ['m4', 'm3', 'm2', 'm1', 'm0']);
    final page = await b.history(_aliceChat, count: 2);
    expect(page.map((m) => m.text), ['m4', 'm3']);
    expect((await b.history(_aliceChat, before: page.last.id, count: 2)).map((m) => m.text), ['m2', 'm1']);
    await b.markRead(_aliceChat, [for (final m in page) m.id]);
  });

  test('read on the phone, read in the mailbox', () async {
    final b = await _open(_bob, 'b');
    _raw('bob@test.local', ['From: alice@test.local', 'To: bob@test.local', 'X-Fog: 1 DDDDDDDDDDDDDDDD', '', 'lu ?']);
    await b.refresh();
    final mail = _server.accounts['bob@test.local']!.boxes['INBOX']!.mails.single;
    expect(mail.flags, isEmpty); // not by only looking for it
    await b.markRead(_aliceChat, [for (final m in await b.history(_aliceChat)) m.id]);
    expect(mail.flags, {r'\Seen'});
  });

  test('no second copy when the provider fills Sent by itself', () async {
    _server.savesSent = true;
    final a = await _open(_alice, 'a');
    await a.addContact(_bob.address, 'Bob');
    await a.sendText(_bobChat, 'une fois');
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(_server.accounts['alice@test.local']!.boxes['Sent']!.mails, hasLength(1));
    expect(await a.history(_bobChat), hasLength(1));
  });

  test('an email to oneself is shown once', () async {
    final a = await _open(_alice, 'a');
    await a.addContact(_alice.address, '');
    await a.sendText(_aliceChat, 'Note');
    await Future<void>.delayed(const Duration(seconds: 1));
    await a.refresh();
    expect((await a.history(_aliceChat)).single.outgoing, isTrue);
    final again = await _open(_alice, 'a2');
    expect((await again.history(_aliceChat)).single.outgoing, isTrue);
  });

  test('errors', () async {
    final s = MailService(plainForTests: true, cacheDir: _tmp);
    addTearDown(s.dispose);
    Future<void> expectKey(Future<void> f, String key) =>
        expectLater(f, throwsA(isA<ServiceError>().having((e) => e.key, 'key', key)));
    await expectKey(
        s.signIn(MailAccount(address: 'alice@test.local', password: 'wrong', servers: _servers)), 'mail_bad_login');
    expect(await const FlutterSecureStorage().read(key: 'mail_account'), isNull);
    await expectKey(
        s.signIn(MailAccount(
            address: 'alice@test.local',
            password: 'pw-a',
            servers: const MailServers('127.0.0.1', '127.0.0.1', imapPort: 1, smtpPort: 1))),
        'mail_no_network');
    // a server without encryption is refused: never a password in clear
    final real = MailService(cacheDir: _tmp);
    addTearDown(real.dispose);
    await expectKey(
        real.signIn(MailAccount(
            address: 'alice@test.local',
            password: 'pw-a',
            servers: _servers)),
        'mail_tls');
  });

  test('a message that cannot be sent disappears, and the connection comes back', () async {
    final a = await _open(_alice, 'a');
    final chat = (await a.addContact(_bob.address, 'Bob')).id;
    final good = a.account!;
    a.account = MailAccount(
        address: 'alice@test.local',
        password: 'pw-a',
        servers: MailServers('127.0.0.1', '127.0.0.1', imapPort: _server.imapPort, smtpPort: 1));
    final deleted = <(int, List<int>)>[];
    a.deletedMessages.listen(deleted.add);
    await expectLater(a.sendText(chat, 'perdu'), throwsA(isA<ServiceError>()));
    await pumpEventQueue();
    expect(deleted.single.$1, chat);
    expect(await a.history(chat), isEmpty);
    a.account = good;
    await a.sendText(chat, 'ok');
    expect(await a.history(chat), hasLength(1));
    // network lost, then back
    _server.cut();
    _raw('alice@test.local', ['From: bob@test.local', 'To: alice@test.local', 'X-Fog: 1 CCCCCCCCCCCCCCCC', '', 'de retour']);
    await a.refresh();
    expect((await a.history(chat)).map((m) => m.text), contains('de retour'));
    expect(_server.logins, greaterThan(1));
  });

  test('signing out erases the account and the files', () async {
    final a = await _open(_alice, 'a');
    final chat = (await a.addContact(_bob.address, 'Bob')).id;
    await a.sendFiles(chat, [('x.png', _noise(20, 20, 3))]);
    expect(Directory('${_tmp.path}/a').listSync(), isNotEmpty);
    await a.signOut();
    expect(Directory('${_tmp.path}/a').existsSync(), isFalse);
    expect(await const FlutterSecureStorage().readAll(), isEmpty);
    expect(a.state, MailState.signedOut);
  });
}
