import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fog_mobile/mail/mail_format.dart';

void main() {
  test('marker', () {
    final id = newFogId();
    expect(parseFogHeader(fogHeaderValue(id)), id);
    expect(parseFogHeader(' 2  $id\r\n'), id); // a later version
    expect(parseFogHeader(null), isNull);
    expect(parseFogHeader(''), isNull);
    expect(parseFogHeader('1 <b>'), isNull);
    expect(messageIds('<a@b>\r\n <c@d> x <e f>'), ['<a@b>', '<c@d>']);
  });

  test('addresses', () {
    expect(normalAddress(' Alice.B+x@Example.com '), 'alice.b+x@example.com');
    for (final bad in ['', 'alice', 'alice@', '@x.com', 'a b@x.com', 'a@x', 'a@x..com', 'a@x.com\r\nBcc: b@y.com', 'a@x.com>']) {
      expect(normalAddress(bad), isNull, reason: bad);
    }
  });

  test('chat and message numbers', () {
    final a = mailChatId('alice@example.com');
    expect(a, mailChatId('Alice@Example.com'));
    expect(a, isNot(mailChatId('bob@example.com')));
    expect(isMailChat(a), isTrue);
    expect(isMailChat(-1001234567890), isFalse); // Telegram
    expect(isMailChat(7123456789), isFalse);
    final d = DateTime(2026, 12, 17);
    final m = mailMessageId(d, 70000);
    expect(m % maxMailParts, 0);
    expect(mailMessageId(d.add(const Duration(seconds: 1)), 0), greaterThan(m + maxMailParts));
  });

  group('sender', () {
    const gmail = ['mx.google.com'];
    SenderCheck check(List<String> h, [String from = 'alice@example.com']) => checkSender(h, from, gmail);

    test('as Gmail writes it', () {
      expect(
          check([
            'mx.google.com;\r\n       dkim=pass header.i=@example.com header.s=s1 header.b=AbC;\r\n'
                '       spf=pass (google.com: domain of alice@example.com designates 1.2.3.4 as permitted sender) smtp.mailfrom=alice@example.com;\r\n'
                '       dmarc=pass (p=QUARANTINE sp=REJECT dis=NONE) header.from=example.com'
          ]),
          SenderCheck.verified);
    });
    test('forged', () {
      expect(check(['mx.google.com; spf=pass smtp.mailfrom=x@evil.com; dmarc=fail (p=NONE) header.from=example.com']),
          SenderCheck.failed);
    });
    test('another domain proves nothing', () {
      expect(check(['mx.google.com; dkim=pass header.i=@evil.com; spf=pass smtp.mailfrom=x@evil.com']), SenderCheck.unknown);
      expect(check(['mx.google.com; dkim=pass header.d=ample.com']), SenderCheck.unknown);
      expect(check(['mx.google.com; dkim=pass header.d=com']), SenderCheck.unknown);
      expect(check(['mx.google.com; dkim=fail header.d=example.com']), SenderCheck.unknown);
      expect(check(['mx.google.com; dmarc=pass header.from=evil.com']), SenderCheck.unknown);
    });
    test('DKIM or SPF of the same domain', () {
      expect(check(['mx.google.com; dkim=pass header.d=example.com']), SenderCheck.verified);
      expect(check(['mx.google.com; dkim=pass header.d=example.com'], 'a@mail.example.com'), SenderCheck.verified);
      expect(check(['mx.google.com; spf=pass smtp.mailfrom=bounce@example.com']), SenderCheck.verified);
    });
    test('headers written by the sender do not count', () {
      expect(check(['evil.com; dmarc=pass header.from=example.com']), SenderCheck.unknown);
      expect(check(['mx.google.com.evil.com; dmarc=pass header.from=example.com']), SenderCheck.unknown);
      expect(check(['notmx.google.com; dmarc=pass header.from=example.com']), SenderCheck.unknown);
      // the first one (the provider's, always on top) wins over a copy below
      expect(
          check([
            'mx.google.com; dmarc=fail header.from=example.com',
            'mx.google.com; dmarc=pass header.from=example.com',
          ]),
          SenderCheck.failed);
    });
    test('results hidden in comments or quotes', () {
      expect(check(['mx.google.com; spf=fail (x; dmarc=pass header.from=example.com) smtp.mailfrom=a@evil.com']),
          SenderCheck.unknown);
      expect(check(['mx.google.com; spf=fail smtp.mailfrom="a; dmarc=pass header.from=example.com"']), SenderCheck.unknown);
      expect(check(['mx.google.com; spf=fail ((x); dmarc=pass) smtp.mailfrom=a@evil.com']), SenderCheck.unknown);
    });
    test('nothing said', () {
      expect(check([]), SenderCheck.unknown);
      expect(checkSender(['mx.google.com; dmarc=pass'], 'a@b.com', const []), SenderCheck.unknown);
    });
  });

  test('replies: the quoted message is removed', () {
    expect(stripQuoted('Yes!\r\n\r\nOn Thu, Dec 17, 2026 at 10:00 AM Bob <b@x.com> wrote:\r\n> Coming?'), 'Yes!');
    expect(stripQuoted('Oui\n\nLe jeu. 17 déc. 2026 à 10:00, Bob <b@x.com> a écrit :\n\n> Tu viens ?'), 'Oui');
    expect(stripQuoted('Oui\n\nLe jeu. 17 déc. 2026 à 10:00, Bob Long Name\n<b@x.com> a écrit :\n> Tu viens ?'), 'Oui');
    expect(stripQuoted('Ok\n\n-----Original Message-----\nFrom: Bob'), 'Ok');
    expect(stripQuoted('Ok\n\nDe : Bob\nEnvoyé : jeudi\nÀ : Alice'), 'Ok');
    expect(stripQuoted('Ok\n-- \nAlice\nCompany'), 'Ok');
    // ordinary texts are left alone
    const text = 'On Monday I wrote: nothing.\nLe train arrive\nFrom: here to there\nBye';
    expect(stripQuoted(text), text);
  });

  test('HTML', () {
    expect(htmlToText('<html><head><title>x</title><style>p{}</style></head><body><p>Hello&nbsp;<b>you</b></p>'
        '<div>1 &lt; 2 &#233;&#x1F600;<br>end</div><div class="gmail_quote">old</div></body>'), 'Hello you\n1 < 2 é😀\nend');
    expect(htmlToText('a<script>alert(1)</script>b<blockquote>q</blockquote>'), 'ab');
  });

  test('subjects', () {
    expect(subjectFor(visible: 'Hello you\nmore'), 'Hello you');
    expect(subjectFor(thread: 'Re: RE: Holidays', visible: 'x'), 'Re: Holidays');
    expect(subjectFor(thread: 'Holidays'), 'Re: Holidays');
    expect(subjectFor(pictures: true), 'Photos');
    expect(subjectFor(), 'Message');
    expect(subjectFor(visible: 'é' * 100).length, 60);
    expect(subjectFor(thread: 'a\r\nBcc: x@y.com').contains('\n'), isFalse);
  });

  test('an email as written', () {
    MailDraft draft({String subject = 'Hello', String name = '', String text = 'x', List<(String, String, Uint8List)> files = const []}) =>
        MailDraft(
            from: 'a@x.com', fromName: name, to: 'b@y.com', subject: subject, text: text, fogId: 'AAAAAAAA',
            messageId: '<1@x.com>', date: DateTime.utc(2026, 12, 7, 5, 3, 9), files: files);
    final simple = buildMail(draft());
    expect(simple, contains('\r\nDate: Mon, 7 Dec 2026 05:03:09 +0000\r\n'));
    expect(simple, contains('\r\nX-Fog: 1 AAAAAAAA\r\n'));
    expect(simple, contains('\r\nContent-Type: text/plain; charset=UTF-8\r\n'));
    expect(simple, endsWith('\r\n\r\neA==\r\n'));
    final hard = buildMail(draft(
        subject: 'é' * 100,
        name: 'Zoé "Z", \r\nBcc: evil@z.com',
        files: [('très long nom ${'é' * 80}.png', 'image/png', Uint8List(500))]));
    for (final l in hard.split('\r\n')) {
      expect(l.length, lessThanOrEqualTo(78), reason: l);
      expect(l.codeUnits.every((c) => c >= 32 && c < 127), isTrue, reason: l);
      expect(l.startsWith('Bcc'), isFalse);
    }
    expect(buildMail(draft(name: r'A "B" \ C')), contains(r'From: "A \"B\" \\ C" <a@x.com>'));
    // every encoded word can be read alone: no letter is cut in two
    for (final m in RegExp(r'=\?UTF-8\?B\?([^?]+)\?=').allMatches(encodedHeader('é😀' * 40))) {
      expect(() => utf8.decode(base64.decode(m.group(1)!)), returnsNormally);
    }
  });

  test('file names', () {
    expect(safeFileName('../../etc/passwd'), '.._.._etc_passwd');
    expect(safeFileName('a\r\nb.png'), 'a__b.png');
    expect(safeFileName('..'), 'file');
    expect(safeFileName(null), 'file');
    expect(safeFileName('${'x' * 300}.png').endsWith('.png'), isTrue);
    expect(cacheName('k', 0, 'photo.PNG'), matches(RegExp(r'^[0-9a-f]{32}\.png$')));
    expect(cacheName('k', 0, 'a/../b'), matches(RegExp(r'^[0-9a-f]{32}$')));
  });

  test('files shared between emails', () {
    expect(splitForMail([5, 5, 5], 10), [[0, 1], [2]]);
    expect(splitForMail([10, 1], 10), [[0], [1]]);
    expect(splitForMail([11], 10), isNull);
    expect(splitForMail([], 10), isEmpty);
  });

  test('providers', () {
    expect(providerFor('a@gmail.com')!.name, 'Gmail');
    expect(providerFor('a@yahoo.co.uk')!.name, 'Yahoo');
    expect(providerFor('a@hotmail.fr')!.servers, isNull);
    expect(providerFor('a@gmail.com.evil.com'), isNull);
    expect(providerFor('a@notgmail.com'), isNull);
    expect(providerOfHost('IMAP.gmail.com')!.name, 'Gmail');
  });
}
