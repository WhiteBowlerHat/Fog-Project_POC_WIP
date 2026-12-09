// The Dart engine against the Python engine (reference values made by
// tool/make_test_vectors.py). Run: flutter test test/engine_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fog_mobile/engine/container.dart';
import 'package:fog_mobile/engine/fog_engine.dart';
import 'package:fog_mobile/engine/images.dart' show decodeImage, encodePng, fingerprint;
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

  group('.fog container', () {
    test('hide -> .fog -> unpack -> recover', () {
      final res = hide(
          key: passphrase, fileName: 'message.txt', data: secret, images: loadDir('$fixtures/py_hidden'));
      final fog = packFog(res);
      final pkg = unpackFog(fog);
      expect(pkg.nonce, res.nonce);
      expect(pkg.images.map((i) => i.name).toList(), res.images.map((o) => o.name).toList());
      final back = recover(key: passphrase, images: pkg.images, nonce: pkg.nonce);
      expect(back.fileName, 'message.txt');
      expect(back.data, secret);
    });

    test('the nonce of the manifest is enough when the PNGs have none', () {
      final res = hide(
          key: passphrase,
          fileName: 'm.txt',
          data: Uint8List.fromList(utf8.encode('salut')),
          images: loadDir('$fixtures/covers').where((i) => i.name.endsWith('.png')).toList(),
          storeNonce: false);
      final pkg = unpackFog(packFog(res));
      expect(utf8.decode(recover(key: passphrase, images: pkg.images, nonce: pkg.nonce).data), 'salut');
    });

    test('broken or incomplete .fog files are refused', () {
      Matcher bad() => throwsA(isA<FogException>().having((e) => e.code, 'code', 'bad_container'));
      expect(() => unpackFog(Uint8List.fromList(utf8.encode('not a zip'))), bad());
      final res = hide(key: 'k', fileName: 'a.txt', data: Uint8List(4), images: loadDir('$fixtures/py_hidden'));
      final fog = packFog(res);
      expect(() => unpackFog(Uint8List.sublistView(fog, 0, fog.length ~/ 2)), bad());
      // a manifest naming an image that is not in the archive
      final missing = HideResult([res.images.first], res.nonce, res.embeddedBytes);
      final pkg = unpackFog(packFog(missing));
      expect(pkg.images.length, 1); // valid archive, but the set is incomplete:
      expect(() => recover(key: 'k', images: pkg.images, nonce: pkg.nonce),
          throwsA(isA<FogException>().having((e) => e.code, 'code', 'bad_data')));
    });
  });

  test('secret message in one image: detected by its nonce, read with the key only', () {
    final covers = loadDir('$fixtures/covers');
    final plain = covers.firstWhere((i) => i.name == 'rgb.png');
    expect(hasFogNonce(plain.bytes), isFalse); // an ordinary PNG is not even tried
    expect(hasFogNonce(Uint8List.fromList(utf8.encode('not an image'))), isFalse);

    final text = utf8.encode('rendez-vous à 18 h, quai nord');
    final photo = covers.firstWhere((i) => i.name.endsWith('.jpg')); // converted to PNG
    final res = hide(
        key: 'clé du chat', fileName: 'message.txt', data: Uint8List.fromList(text), images: [photo],
        extensions: extensionsFor(['jpg']));
    expect(res.images.length, 1);
    final png = res.images.single.png;
    expect(hasFogNonce(png), isTrue);
    // the receiver only has the image (renamed by the messaging) and the key
    final back = recover(key: 'clé du chat', images: [InputImage('IMG_20261208_101500.png', png)]);
    expect(back.fileName, 'message.txt');
    expect(utf8.decode(back.data), 'rendez-vous à 18 h, quai nord');
    expect(() => recover(key: 'autre clé', images: [InputImage('x.png', png)]),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'bad_data')));
  });

  test('secret spread over several images (album): any order, any names, all needed', () {
    final covers = loadDir('$fixtures/covers').where((i) => i.name.endsWith('.png')).toList();
    final text = Uint8List.fromList(utf8.encode('message en plusieurs images ' * 20));
    final res = hide(key: 'k', fileName: 'message.txt', data: text, images: covers);
    expect(res.images.length, covers.length);
    expect(res.images.every((o) => hasFogNonce(o.png)), isTrue); // each image is detected
    // received reversed and renamed by Telegram
    final received = [
      for (final (i, o) in res.images.reversed.indexed) InputImage('IMG_20261208_17030$i.png', o.png),
    ];
    expect(recover(key: 'k', images: received).data, text);
    expect(() => recover(key: 'k', images: received.sublist(1)),
        throwsA(isA<FogException>().having((e) => e.code, 'code', 'bad_data')));
  });

  test('a file over more than 10 images (several albums): same nonce, put together, read', () {
    final rnd = Random(7);
    final covers = [
      for (var i = 0; i < 14; i++)
        InputImage('c$i.png',
            encodePng(RawImage(40, 30, 3, Uint8List.fromList(List.generate(40 * 30 * 3, (_) => rnd.nextInt(256)))))),
    ];
    final file = Uint8List.fromList(List.generate(1500, (_) => rnd.nextInt(256)));
    final res = hide(key: 'k', fileName: 'plan.pdf', data: file, images: covers);
    expect(res.images.length, 14);
    final nonces = res.images.map((o) => readFogNonce(o.png)).toSet();
    expect(nonces, {res.nonce}); // one nonce for the whole secret: it groups the images
    expect(readFogNonce(covers.first.bytes), isNull);
    // received in two albums, out of order, mixed with an ordinary PNG
    final received = [
      for (final (i, o) in [...res.images.skip(10), ...res.images.take(10)].indexed) InputImage('IMG_$i.png', o.png),
    ]..shuffle(rnd);
    final set = received.where((i) => readFogNonce(i.bytes) == res.nonce).toList();
    expect(set.length, 14);
    final back = recover(key: 'k', images: set);
    expect(back.fileName, 'plan.pdf');
    expect(back.data, file);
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
