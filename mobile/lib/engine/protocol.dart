// The Fog bit-stream protocol, identical to the Python engine (fog/fastfog.py):
//
//   [flag: 1 bit] [file type] [file name] [message size] [tag: 16 bytes] [data]
//
//   flag 0 -> extension of exactly 3 bytes: EEE
//   flag 1 -> letter | ext length (ASCII digits) | letter | ext bytes
//   name   -> letter | name length (digits) | letter | name bytes
//   size   -> letter | size (digits) | letter
//   tag    -> HMAC-SHA256(">BHHQ" header + ext + name + data)[0:16]
//
// Delimiter letters are random [a-z].
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

const nonceLength = 24;
const tagLength = 16;
const stdExtLength = 3;
const maxExtBytes = 255;
const extLenDigits = 3;
const sizeDigits = 15;
const maxNameBytes = 255;
const nonceKey = 'Nonce';

/// Error with a stable code (translated by the interface) and an English message
/// (the one of the Python engine).
class FogException implements Exception {
  final String code;
  final String message;
  final Map<String, Object> args;
  const FogException(this.code, this.message, [this.args = const {}]);

  @override
  String toString() => message;
}

const badDataMessage = 'no valid hidden data found: wrong key, wrong image set, '
    'or the images were modified/re-encoded';

FogException badData() => const FogException('bad_data', badDataMessage);

const _badChars = {'/', '\\', ':', '*', '?', '"', '<', '>', '|'};

bool _isBadChar(int rune) => rune < 32 || _badChars.contains(String.fromCharCode(rune));

final Random _secure = Random.secure();

int _letter() => 0x61 + _secure.nextInt(26);

bool _isLetter(int b) => b >= 0x61 && b <= 0x7a;

/// Validates an extension (no dot) and returns its UTF-8 bytes.
Uint8List extensionBytes(String ext) {
  if (ext.runes.any(_isBadChar)) {
    throw FogException('invalid_ext', 'invalid character in file extension "$ext"');
  }
  final raw = Uint8List.fromList(utf8.encode(ext));
  if (raw.length > maxExtBytes) {
    throw const FogException('ext_too_long', 'file extension longer than $maxExtBytes bytes');
  }
  return raw;
}

/// Replaces characters that are invalid in file names (used when hiding).
String cleanName(String name) =>
    String.fromCharCodes(name.runes.map((r) => _isBadChar(r) ? 0x5f : r));

/// Validates a file name (without extension) and returns its UTF-8 bytes.
Uint8List nameBytes(String name, int extLen) {
  if (name == '.' || name == '..' || name.runes.any(_isBadChar)) {
    throw FogException('invalid_name', 'invalid file name "$name"');
  }
  final raw = Uint8List.fromList(utf8.encode(name));
  if (raw.length + (extLen > 0 ? extLen + 1 : 0) > maxNameBytes) {
    throw const FogException('name_too_long', 'file name longer than $maxNameBytes bytes');
  }
  return raw;
}

/// (name, extension) of a file name, like Python's os.path.splitext on a base
/// name: the extension is the text after the last dot (a leading dot does not count).
(String, String) splitName(String fileName) {
  final base = fileName.split(RegExp(r'[/\\]')).last;
  final dot = base.lastIndexOf('.');
  for (var i = 0; i < dot; i++) {
    if (base[i] != '.') return (base.substring(0, dot), base.substring(dot + 1));
  }
  return (base, ''); // no dot, or only leading dots (".bashrc")
}

Uint8List mac(Uint8List macKey, int flag, Uint8List ext, Uint8List name, Uint8List data) {
  final header = ByteData(13)
    ..setUint8(0, flag)
    ..setUint16(1, ext.length)
    ..setUint16(3, name.length)
    ..setUint64(5, data.length);
  final h = HMac(SHA256Digest(), 64)..init(KeyParameter(macKey));
  h.update(header.buffer.asUint8List(), 0, 13);
  h.update(ext, 0, ext.length);
  h.update(name, 0, name.length);
  h.update(data, 0, data.length);
  final out = Uint8List(32);
  h.doFinal(out, 0);
  return Uint8List.sublistView(out, 0, tagLength);
}

/// (flag, body): flag is the 1-bit standard indicator, body the bytes after it.
(int, Uint8List) buildPayload(String ext, String name, Uint8List data, Uint8List macKey) {
  final extB = extensionBytes(ext);
  final nameB = nameBytes(name, extB.length);
  final flag = extB.length == stdExtLength ? 0 : 1;
  final tag = mac(macKey, flag, extB, nameB, data);
  final b = BytesBuilder(copy: false);
  void ascii(int v) => b.add(ascii_(v));
  if (flag == 1) {
    b.addByte(_letter());
    ascii(extB.length);
    b.addByte(_letter());
  }
  b.add(extB);
  b.addByte(_letter());
  ascii(nameB.length);
  b.addByte(_letter());
  b.add(nameB);
  b.addByte(_letter());
  ascii(data.length);
  b.addByte(_letter());
  b.add(tag);
  b.add(data);
  return (flag, b.toBytes());
}

List<int> ascii_(int v) => v.toString().codeUnits;

/// Bits needed to hide a file of `size` bytes named `fileName` (same layout as
/// buildPayload, without reading the file).
int requiredBits(String fileName, int size) {
  final (stem, ext) = splitName(fileName);
  final extB = extensionBytes(ext);
  final nameB = nameBytes(cleanName(stem), extB.length);
  var n = extB.length +
      2 + nameB.length.toString().length + nameB.length +
      2 + size.toString().length + tagLength + size;
  if (extB.length != stdExtLength) n += 2 + extB.length.toString().length;
  return 1 + 8 * n;
}

/// Source of bits for parsePayload (reads the images in the keyed order).
abstract class BitSource {
  int get remaining;
  int bit();
}

class PayloadReader {
  final BitSource src;
  final void Function(int bytes)? onBytes;
  PayloadReader(this.src, {this.onBytes});

  int bit() {
    if (src.remaining <= 0) throw badData();
    return src.bit();
  }

  int byte() {
    var v = 0;
    for (var i = 0; i < 8; i++) {
      v = (v << 1) | bit();
    }
    return v;
  }

  Uint8List take(int n) {
    if (n * 8 > src.remaining) throw badData();
    final out = Uint8List(n);
    const chunk = 4096;
    var done = 0;
    while (done < n) {
      final k = min(chunk, n - done);
      for (var i = 0; i < k; i++) {
        out[done + i] = byte();
      }
      done += k;
      onBytes?.call(k);
    }
    return out;
  }

  int field(int maxDigits) {
    if (!_isLetter(byte())) throw badData();
    final digits = StringBuffer();
    var count = 0;
    while (true) {
      final b = byte();
      if (b >= 0x30 && b <= 0x39) {
        digits.writeCharCode(b);
        count++;
        if (count > maxDigits) throw badData();
      } else if (_isLetter(b)) {
        break;
      } else {
        throw badData();
      }
    }
    if (count == 0) throw badData();
    return int.parse(digits.toString());
  }
}

/// Reads and authenticates the payload. Returns (extension, name, data).
(String, String, Uint8List) parsePayload(PayloadReader r, Uint8List macKey,
    {void Function(int size)? onSize}) {
  final flag = r.bit();
  int extLen;
  if (flag == 1) {
    extLen = r.field(extLenDigits);
    if (extLen > maxExtBytes) throw badData();
  } else {
    extLen = stdExtLength;
  }
  final extB = r.take(extLen);
  final nameLen = r.field(extLenDigits);
  if (nameLen > maxNameBytes) throw badData();
  final nameB = r.take(nameLen);
  final size = r.field(sizeDigits);
  onSize?.call(size);
  final tag = r.take(tagLength);
  final data = r.take(size);
  final expected = mac(macKey, flag, extB, nameB, data);
  var diff = 0;
  for (var i = 0; i < tagLength; i++) {
    diff |= tag[i] ^ expected[i];
  }
  if (diff != 0) throw badData();
  try {
    final ext = utf8.decode(extB);
    extensionBytes(ext);
    final name = utf8.decode(nameB);
    nameBytes(name, extB.length);
    return (ext, name, data);
  } on FormatException {
    throw const FogException(
        'invalid_hidden_name', 'the hidden file name or type contains invalid characters');
  } on FogException {
    throw const FogException(
        'invalid_hidden_name', 'the hidden file name or type contains invalid characters');
  }
}

/// scrypt(passphrase, salt = nonce) -> (cipher key, MAC key), 32 bytes each.
(Uint8List, Uint8List) deriveKeys(String passphrase, Uint8List nonce) {
  final s = Scrypt()..init(ScryptParameters(1 << 14, 8, 1, 64, nonce));
  final dk = s.process(Uint8List.fromList(utf8.encode(passphrase)));
  return (Uint8List.sublistView(dk, 0, 32), Uint8List.sublistView(dk, 32, 64));
}
