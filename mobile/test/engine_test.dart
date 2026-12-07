// The Dart engine against the Python engine (reference values made by
// tool/make_test_vectors.py). Run: flutter test test/engine_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fog_mobile/engine/fog_engine.dart';
import 'package:fog_mobile/engine/images.dart' show decodeImage, fingerprint;
import 'package:fog_mobile/engine/keystream.dart';
import 'package:fog_mobile/engine/protocol.dart' show deriveKeys, mac;

const fixtures = 'test/fixtures';

Uint8List hex(String s) =>
    Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

String toHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

List<InputImage> loadDir(String dir) {
  final files = Directory(dir).listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  return [for (final f in files) InputImage(f.uri.pathSegments.last, f.readAsBytesSync())];
}

void main() {
  final v = jsonDecode(File('$fixtures/vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final key = hex(v['xchacha20']['key']);
  final nonce = hex(v['xchacha20']['nonce']);
  final hidden = v['hidden'] as Map<String, dynamic>;
  final secret = hex(hidden['data']);
  final passphrase = hidden['passphrase'] as String;

  test('XChaCha20 keystream = pycryptodome', () {
    expect(toHex(XChaCha20(key, nonce).take(300)), v['xchacha20']['stream']);
  });

  test('scrypt keys = Python', () {
    final (ck, mk) = deriveKeys(v['scrypt']['passphrase'], hex(v['scrypt']['nonce']));
    expect(toHex(ck), v['scrypt']['cipher_key']);
    expect(toHex(mk), v['scrypt']['mac_key']);
  });

  test('randbelow = Python', () {
    final ks = Keystream(key, nonce);
    final ns = (v['randbelow']['ns'] as List).cast<int>();
    final got = [for (final n in ns) for (var i = 0; i < 3; i++) ks.randbelow(n)];
    expect(got, (v['randbelow']['values'] as List).cast<int>());
  });

  test('position stream = Python', () {
    final ps = PositionStream(Keystream(key, nonce), v['positions']['total']);
    expect([for (var i = 0; i < 60; i++) ps.next()], (v['positions']['first'] as List).cast<int>());
  });

  test('HMAC tag = Python', () {
    final m = v['mac'];
    expect(toHex(mac(hex(m['key']), m['flag'], hex(m['ext']), hex(m['name']), hex(m['data']))), m['tag']);
  });

  test('fingerprints and modes = Python', () {
    final fps = v['fingerprints'] as Map<String, dynamic>;
    for (final name in fps.keys) {
      final raw = decodeImage(InputImage(name, File('$fixtures/covers/$name').readAsBytesSync()));
      expect(raw.mode, fps[name]['mode'], reason: name);
      expect(toHex(fingerprint(raw)), fps[name]['sha256'], reason: name);
    }
  });

  test('requiredBits = Python required_bits', () {
    for (final r in v['required_bits'] as List) {
      expect(requiredBits(r['name'], r['size']), r['bits'], reason: r['name']);
    }
  });

  test('recovers a file hidden by the Python engine (nonce in the metadata)', () {
    final res = recover(key: passphrase, images: loadDir('$fixtures/py_hidden'));
    expect(res.fileName, hidden['file_name']);
    expect(res.data, secret);
  });

  test('recovers a file hidden by the Python engine (nonce given by hand)', () {
    final imgs = loadDir('$fixtures/py_hidden_nonce');
    expect(() => recover(key: passphrase, images: imgs),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'no_nonce')));
    final res = recover(key: passphrase, images: imgs, nonce: hidden['nonce_of_py_hidden_nonce']);
    expect(res.data, secret);
  });

  test('wrong key or missing image -> bad_data', () {
    final imgs = loadDir('$fixtures/py_hidden');
    expect(() => recover(key: 'wrong', images: imgs),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'bad_data')));
    expect(() => recover(key: passphrase, images: imgs.sublist(1)),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'bad_data')));
  });

  test('hide then recover in Dart, JPG converted; outputs kept for the Python check', () {
    final covers = loadDir('$fixtures/covers');
    expect(
        () => hide(key: 'k', fileName: 'a.txt', data: Uint8List(10), images: covers),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'format_not_allowed')));
    expect(
        () => hide(key: 'k', fileName: 'a.bin', data: Uint8List(5000), images: covers,
            extensions: extensionsFor(['jpg'])),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'too_small')));

    final stages = <String>[];
    var last = 0.0;
    final res = hide(
      key: passphrase,
      fileName: 'dart secret.md',
      data: secret,
      images: covers,
      extensions: extensionsFor(['jpg']),
      progress: (stage, f) {
        expect(f, greaterThanOrEqualTo(last));
        last = f;
        if (stages.isEmpty || stages.last != stage) stages.add(stage);
      },
    );
    expect(stages, ['load', 'prepare', 'embed', 'save']);
    expect(res.images.map((o) => o.name).toList(), ['palette.png', 'photo.png', 'rgb.png', 'rgba.png']);
    final back = recover(
        key: passphrase, images: [for (final o in res.images) InputImage(o.name, o.png)]);
    expect(back.fileName, 'dart secret.md');
    expect(back.data, secret);

    // for the Python engine: build/test_out/dart_hidden + expected.json
    final out = Directory('build/test_out/dart_hidden');
    if (out.existsSync()) out.deleteSync(recursive: true);
    out.createSync(recursive: true);
    for (final o in res.images) {
      File('${out.path}/${o.name}').writeAsBytesSync(o.png);
    }
    File('build/test_out/expected.json').writeAsStringSync(
        jsonEncode({'passphrase': passphrase, 'file_name': 'dart secret.md', 'data': toHex(secret)}));
  });
}
