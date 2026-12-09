// Hide / recover a file in a set of images, in memory (the phone gives bytes,
// not paths). Same steps and results as fog() / wind() of the Python engine:
// images hidden on a PC can be recovered on the phone and the other way round.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'images.dart';
import 'keystream.dart';
import 'protocol.dart';

export 'images.dart'
    show InputImage, RawImage, extensionsFor, extensionOf, nativeExtensions, convertibleFormats,
        largeImagePixels, bytesPerPixelInMemory, imageSize, isPng;
export 'protocol.dart' show FogException, requiredBits, splitName;

/// Progress callback: stage ("load", "prepare", "embed", "save" when hiding;
/// "load", "prepare", "read", "write" when recovering) and fraction (0..1).
/// It may throw to cancel: nothing is produced before "save" / "write".
typedef Progress = void Function(String stage, double fraction);

class OutputImage {
  final String name;
  final Uint8List png;
  const OutputImage(this.name, this.png);
}

class HideResult {
  final List<OutputImage> images;
  final String nonce; // base64
  final int embeddedBytes;
  const HideResult(this.images, this.nonce, this.embeddedBytes);
}

class RecoverResult {
  final String fileName;
  final Uint8List data;
  const RecoverResult(this.fileName, this.data);
}

/// Progress of hide(): work units per pixel (load, prepare, save) and per bit.
class _HideProgress {
  static const weights = {'load': 3, 'prepare': 1, 'embed': 20, 'save': 14};
  final Progress? callback;
  late final int total;
  int done = 0;

  _HideProgress(this.callback, int pixels, int bits) {
    final w = weights;
    total = max(1, pixels * (w['load']! + w['prepare']! + w['save']!) + bits * w['embed']!);
  }

  void advance(String stage, [int units = 0]) {
    done += units * weights[stage]!;
    callback?.call(stage, min(1.0, done / total));
  }
}

/// Progress of recover(): the hidden size is only known after the header, so
/// the bar starts with an estimate and is re-scaled (it never goes backwards).
class _RecoverProgress {
  static const weights = {'load': 3, 'prepare': 1, 'read': 20 * 8, 'write': 0};
  static const pixelShare = 0.15;
  final Progress? callback;
  late int total;
  int done = 0;
  double base = 0;
  int baseDone = 0;

  _RecoverProgress(this.callback, int pixels) {
    total = max(1, (pixels * (weights['load']! + weights['prepare']!) / pixelShare).round());
  }

  double get fraction {
    final rest = max(1, total - baseDone);
    return min(1.0, base + (1 - base) * (done - baseDone) / rest);
  }

  void advance(String stage, [int units = 0]) {
    done += units * weights[stage]!;
    callback?.call(stage, fraction);
  }

  void setDataSize(int nbytes) {
    base = fraction;
    baseDone = done;
    total = done + max(1, nbytes * weights['read']!);
  }

  void finish(String stage) => callback?.call(stage, 1.0);
}

/// Total capacity of the images, in bits (1 bit per pixel; headers only).
int capacityBits(List<InputImage> images) {
  var t = 0;
  for (final im in images) {
    final (w, h) = imageSize(im);
    t += w * h;
  }
  return t;
}

/// Output names, always .png (photo.jpg -> photo.png); duplicates get a suffix:
/// image.png, image_2.png...
List<String> outputNames(List<String> inputNames) {
  final used = <String>{};
  final names = <String>[];
  for (final n in inputNames) {
    final (stem, _) = splitName(n);
    var out = '$stem.png';
    var i = 2;
    while (used.contains(out.toLowerCase())) {
      out = '${stem}_$i.png';
      i++;
    }
    used.add(out.toLowerCase());
    names.add(out);
  }
  return names;
}

Uint8List _randomNonce() {
  final r = Random.secure();
  return Uint8List.fromList(List<int>.generate(nonceLength, (_) => r.nextInt(256)));
}

/// Hides the file (`fileName`, `data`) in `images` and returns the new PNGs.
/// `extensions`: input formats allowed (PNG only by default, see extensionsFor).
HideResult hide({
  required String key,
  required String fileName,
  required Uint8List data,
  required List<InputImage> images,
  bool storeNonce = true,
  Set<String> extensions = nativeExtensions,
  Progress? progress,
}) {
  if (images.isEmpty) {
    throw const FogException('no_images', 'no usable image in the image bank');
  }
  for (final im in images) {
    if (!extensions.contains(extensionOf(im.name))) {
      throw FogException('format_not_allowed', 'image format not allowed (not PNG): ${im.name}',
          {'name': im.name});
    }
  }
  final pixels = <int>[];
  for (final im in images) {
    try {
      final (w, h) = imageSize(im);
      pixels.add(w * h);
    } catch (_) {
      throw FogException('unreadable', 'cannot read the image ${im.name}', {'name': im.name});
    }
  }
  final tracker = _HideProgress(progress, pixels.fold(0, (a, b) => a + b),
      requiredBits(fileName, data.length));
  tracker.advance('load');
  final raws = <RawImage>[];
  for (var i = 0; i < images.length; i++) {
    raws.add(decodeImage(images[i]));
    tracker.advance('load', pixels[i]);
  }
  final order = canonicalOrder(raws, onImage: (i) => tracker.advance('prepare', pixels[i]));
  final set = ImageSet([for (final i in order) raws[i]]);

  final (stem, ext) = splitName(fileName);
  final nonce = _randomNonce();
  final (cipherKey, macKey) = deriveKeys(key, nonce);
  final (flag, body) = buildPayload(ext, cleanName(stem), data, macKey);

  final nbits = 1 + 8 * body.length;
  if (nbits > set.total) {
    throw FogException(
        'too_small',
        'message needs $nbits bits but the images only offer ${set.total} pixels (1 bit per pixel)',
        {'need': nbits, 'have': set.total});
  }

  final positions = PositionStream(Keystream(cipherKey, nonce), set.total);
  final step = max(1, nbits ~/ 200);
  set.writeBit(positions.next(), flag);
  var written = 1;
  for (final byte in body) {
    for (var shift = 7; shift >= 0; shift--) {
      set.writeBit(positions.next(), (byte >> shift) & 1);
      written++;
      if (written % step == 0) tracker.advance('embed', step);
    }
  }
  tracker.advance('embed', nbits % step);

  tracker.advance('save'); // from here on, the images are produced
  final snonce = base64.encode(nonce);
  final names = outputNames([for (final im in images) im.name]);
  final out = <OutputImage>[];
  for (var i = 0; i < raws.length; i++) {
    out.add(OutputImage(names[i], encodePng(raws[i], nonce: storeNonce ? snonce : null)));
    tracker.advance('save', pixels[i]);
  }
  return HideResult(out, snonce, (nbits + 7) ~/ 8);
}

class _SetReader implements BitSource {
  final ImageSet set;
  final PositionStream positions;
  @override
  int remaining;
  _SetReader(this.set, this.positions) : remaining = set.total;

  @override
  int bit() {
    remaining--;
    return set.readBit(positions.next());
  }
}

/// Recovers the hidden file from the PNGs produced by hide() (or by the PC
/// version). `nonce` (base64) is only needed if the PNG metadata was stripped.
RecoverResult recover({
  required String key,
  required List<InputImage> images,
  String? nonce,
  Progress? progress,
}) {
  if (images.isEmpty) {
    throw const FogException('no_images', 'no usable image in the image bank');
  }
  final headers = <PngHeader>[];
  for (final im in images) {
    if (!isPng(im.bytes)) {
      throw FogException(
          'not_png',
          '${im.name} is not a PNG image (a messaging app may have converted it)',
          {'name': im.name});
    }
    try {
      headers.add(readPngHeader(im.bytes));
    } catch (_) {
      throw FogException('unreadable', 'cannot read the image ${im.name}', {'name': im.name});
    }
  }
  final pixels = [for (final h in headers) h.width * h.height];
  final tracker = _RecoverProgress(progress, pixels.fold(0, (a, b) => a + b));
  tracker.advance('load');

  var nonceText = nonce?.trim();
  if (nonceText == null || nonceText.isEmpty) {
    final found = {for (final h in headers) h.texts[nonceKey]}..remove(null);
    if (found.isEmpty) {
      throw const FogException(
          'no_nonce', 'no nonce in the image metadata; pass it explicitly (--nonce)');
    }
    if (found.length > 1) {
      throw const FogException(
          'different_nonces', 'images carry different nonces (not from the same hiding run)');
    }
    nonceText = found.first!;
  }
  Uint8List nonceBytes;
  try {
    if (!RegExp(r'^[A-Za-z0-9+/]*={0,2}$').hasMatch(nonceText) || nonceText.length % 4 != 0) {
      throw const FormatException();
    }
    nonceBytes = base64.decode(nonceText);
  } on FormatException {
    throw const FogException('bad_nonce', 'nonce is not valid base64');
  }
  if (nonceBytes.length != nonceLength) {
    throw const FogException('nonce_length', 'nonce must be $nonceLength bytes');
  }

  final raws = <RawImage>[];
  for (var i = 0; i < images.length; i++) {
    raws.add(decodeImage(images[i]));
    tracker.advance('load', pixels[i]);
  }
  final order = canonicalOrder(raws, onImage: (i) => tracker.advance('prepare', pixels[i]));
  final set = ImageSet([for (final i in order) raws[i]]);

  final (cipherKey, macKey) = deriveKeys(key, nonceBytes);
  final positions = PositionStream(Keystream(cipherKey, nonceBytes), set.total);
  final reader =
      PayloadReader(_SetReader(set, positions), onBytes: (n) => tracker.advance('read', n));
  final (ext, name, data) = parsePayload(reader, macKey, onSize: tracker.setDataSize);

  tracker.advance('write');
  final fileName = (name.isEmpty ? 'out' : name) + (ext.isEmpty ? '' : '.$ext');
  tracker.finish('write');
  return RecoverResult(fileName, data);
}

/// True if `bytes` is a PNG carrying a Fog nonce (a "Nonce" text chunk): a
/// cheap test, without decoding the pixels, before trying to recover.
bool hasFogNonce(Uint8List bytes) {
  try {
    return readPngHeader(bytes).texts.containsKey(nonceKey);
  } catch (_) {
    return false;
  }
}

/// The Fog nonce of a PNG (its "Nonce" text chunk), or null. All the images of
/// one secret carry the same nonce: it tells which images go together.
String? readFogNonce(Uint8List bytes) {
  try {
    return readPngHeader(bytes).texts[nonceKey];
  } catch (_) {
    return null;
  }
}
