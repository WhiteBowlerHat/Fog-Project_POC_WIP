// Chat keys: generated passwords, QR format, stored keys, fingerprints.
import 'package:flutter_test/flutter_test.dart';
import 'package:fog_mobile/telegram/fog_store.dart';

void main() {
  test('generated passwords: 16 characters, all kinds, nothing ambiguous, never the same', () {
    final seen = <String>{};
    for (var i = 0; i < 200; i++) {
      final p = generatePassword();
      expect(p.length, 16);
      expect(p, matches(RegExp('[a-z]')));
      expect(p, matches(RegExp('[A-Z]')));
      expect(p, matches(RegExp('[0-9]')));
      expect(p, matches(RegExp(r'[^A-Za-z0-9]')));
      expect(p, isNot(matches(RegExp('[0O1lI]'))));
      expect(passwordStrength(p), 4);
      seen.add(p);
    }
    expect(seen.length, 200);
  });

  test('password strength', () {
    expect(passwordStrength('abc'), 0); // too short
    expect(passwordStrength('aaaaaaaaaaaa'), 0);
    expect(passwordStrength('motdepasse'), 0); // 10 lower case letters: one kind only
    expect(passwordStrength('Motdepasse1'), 2);
    expect(passwordStrength('Mot-de-passe-2026'), 4);
  });

  test('QR keys: 256 random bits, read back, other codes refused', () {
    final s = newQrSecret();
    expect(s.length, 43);
    expect(newQrSecret(), isNot(s));
    expect(parseQrPayload(qrPayload(s)), s);
    expect(parseQrPayload(s), isNull); // no prefix
    expect(parseQrPayload('https://example.org'), isNull);
    expect(parseQrPayload('${qrKeyPrefix}tooshort'), isNull);
    expect(parseQrPayload(null), isNull);
  });

  test('stored keys keep their mode; an old plain key is a password', () {
    for (final k in [ChatKey(KeyMode.qr, newQrSecret()), const ChatKey(KeyMode.password, 'p@ss "word" {}')]) {
      final back = ChatKey.decode(k.encode())!;
      expect(back.mode, k.mode);
      expect(back.secret, k.secret);
    }
    final old = ChatKey.decode('ancienne clé')!;
    expect(old.mode, KeyMode.password);
    expect(old.secret, 'ancienne clé');
    expect(ChatKey.decode(null), isNull);
  });

  test('fingerprints: same key -> same code, other key -> other code', () {
    final a = keyFingerprint('clé A');
    expect(a, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));
    expect(keyFingerprint('clé A'), a);
    expect(keyFingerprint('clé B'), isNot(a));
  });
}
