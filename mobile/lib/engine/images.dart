// Images: decoding to 8-bit RGB / RGBA (like the Python engine's _normalize),
// fingerprints, the "one long run of pixels" view, and PNG writing with the
// "Nonce" text chunk.
//
// Compatibility with the Python engine: the receiver decodes the PNGs written by
// the sender (8-bit RGB or RGBA). The colour type of the PNG decides the mode,
// as with Pillow: an RGB PNG stays RGB even with a tRNS chunk.
import 'dart:convert';
import 'dart:io' show ZLibDecoder;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:pointycastle/export.dart';

import 'protocol.dart';

/// Images of about 9460 x 9460 pixels or more get a warning (memory, time).
const largeImagePixels = 89478485;
const bytesPerPixelInMemory = 4;

const nativeExtensions = {'.png'};
const convertibleFormats = {
  'jpg': ['.jpg', '.jpeg'],
  'tiff': ['.tif', '.tiff'],
  'bmp': ['.bmp'],
  'webp': ['.webp'],
};

/// PNG + the extensions of the given convertible formats.
Set<String> extensionsFor(Iterable<String> formats) => {
      ...nativeExtensions,
      for (final f in formats) ...?convertibleFormats[f],
    };

String extensionOf(String name) {
  final (_, ext) = splitName(name);
  return ext.isEmpty ? '' : '.${ext.toLowerCase()}';
}

/// An image given by the user: its file name and its bytes.
class InputImage {
  final String name;
  final Uint8List bytes;
  const InputImage(this.name, this.bytes);
}

/// 8-bit pixels, row-major, 3 (RGB) or 4 (RGBA) bytes per pixel.
class RawImage {
  final int width;
  final int height;
  final int channels;
  final Uint8List pixels;
  RawImage(this.width, this.height, this.channels, this.pixels);

  int get pixelCount => width * height;
  String get mode => channels == 4 ? 'RGBA' : 'RGB';
}

// --------------------------------------------------------------------------
// PNG headers and text chunks (read directly from the file)
// --------------------------------------------------------------------------
const _pngSignature = [137, 80, 78, 71, 13, 10, 26, 10];

bool isPng(Uint8List b) {
  if (b.length < 8) return false;
  for (var i = 0; i < 8; i++) {
    if (b[i] != _pngSignature[i]) return false;
  }
  return true;
}

class PngHeader {
  final int width, height, bitDepth, colorType;
  final bool hasTransparency;
  final Map<String, String> texts;
  PngHeader(this.width, this.height, this.bitDepth, this.colorType, this.hasTransparency,
      this.texts);

  /// Channels after normalization, like Pillow's mode + _normalize.
  int get channels {
    switch (colorType) {
      case 2: // RGB (a tRNS chunk does not make it RGBA, as with Pillow)
        return 3;
      case 6: // RGBA
      case 4: // grey + alpha
        return 4;
      default: // grey (0) or palette (3): RGBA only if transparency is given
        return hasTransparency ? 4 : 3;
    }
  }
}

/// IHDR, tRNS and text chunks of a PNG, without decoding the pixels.
PngHeader readPngHeader(Uint8List b) {
  if (!isPng(b)) throw const FormatException('not a PNG');
  final bd = ByteData.sublistView(b);
  var pos = 8;
  int? w, h, depth, color;
  var trns = false;
  final texts = <String, String>{};
  while (pos + 8 <= b.length) {
    final len = bd.getUint32(pos);
    final type = String.fromCharCodes(b, pos + 4, pos + 8);
    final data = pos + 8;
    if (data + len > b.length) break;
    if (type == 'IHDR') {
      w = bd.getUint32(data);
      h = bd.getUint32(data + 4);
      depth = b[data + 8];
      color = b[data + 9];
    } else if (type == 'tRNS') {
      trns = true;
    } else if (type == 'tEXt' || type == 'zTXt' || type == 'iTXt') {
      final chunk = Uint8List.sublistView(b, data, data + len);
      final zero = chunk.indexOf(0);
      if (zero > 0) {
        final key = latin1.decode(chunk.sublist(0, zero));
        try {
          if (type == 'tEXt') {
            texts[key] = latin1.decode(chunk.sublist(zero + 1));
          } else if (type == 'zTXt') {
            texts[key] = latin1.decode(ZLibDecoder().convert(chunk.sublist(zero + 2)));
          } else {
            // iTXt: keyword 0 flag method lang 0 translated 0 text
            final compressed = chunk[zero + 1] == 1;
            var p = zero + 3;
            p = chunk.indexOf(0, p) + 1; // language tag
            p = chunk.indexOf(0, p) + 1; // translated keyword
            final raw = chunk.sublist(p);
            texts[key] = utf8.decode(compressed ? ZLibDecoder().convert(raw) : raw);
          }
        } catch (_) {
          // unreadable text chunk: ignored
        }
      }
    } else if (type == 'IEND') {
      break;
    }
    pos = data + len + 4; // + CRC
  }
  if (w == null || h == null || depth == null || color == null) {
    throw const FormatException('PNG without IHDR');
  }
  return PngHeader(w, h, depth, color, trns, texts);
}

// --------------------------------------------------------------------------
// Decoding
// --------------------------------------------------------------------------
/// (width, height) of an image, reading only its header.
(int, int) imageSize(InputImage im) {
  if (isPng(im.bytes)) {
    final hdr = readPngHeader(im.bytes);
    return (hdr.width, hdr.height);
  }
  final dec = img.findDecoderForData(im.bytes);
  final info = dec?.startDecode(im.bytes);
  if (info == null) throw FormatException('unreadable image: ${im.name}');
  return (info.width, info.height);
}

int _to8(num v, img.Format f) {
  switch (f) {
    case img.Format.uint8:
      return v.toInt();
    case img.Format.uint16:
      return v.toInt() >> 8; // keep the high byte, like Pillow
    case img.Format.float16:
    case img.Format.float32:
    case img.Format.float64:
      return (v * 255).round().clamp(0, 255);
    default:
      final max = img.formatMaxValue[f] ?? 255;
      return (v * 255 / max).round().clamp(0, 255);
  }
}

RawImage _toRaw(img.Image image, int channels) {
  final w = image.width, h = image.height;
  final out = Uint8List(w * h * channels);
  // fast path: 8-bit pixels already in the right layout
  if (!image.hasPalette &&
      image.format == img.Format.uint8 &&
      image.numChannels == channels &&
      image.rowStride == w * channels) {
    out.setAll(0, image.toUint8List().sublist(0, out.length));
    return RawImage(w, h, channels, out);
  }
  final palette = image.hasPalette;
  final fmt = palette ? image.palette!.format : image.format;
  final nc = palette ? 4 : image.numChannels;
  var i = 0;
  for (final p in image) {
    int r, g, b, a;
    if (palette) {
      r = _to8(p.r, fmt);
      g = _to8(p.g, fmt);
      b = _to8(p.b, fmt);
      a = _to8(p.a, fmt);
      if (image.palette!.numChannels < 4) a = 255;
    } else if (nc <= 2) {
      r = g = b = _to8(p[0], fmt);
      a = nc == 2 ? _to8(p[1], fmt) : 255;
    } else {
      r = _to8(p[0], fmt);
      g = _to8(p[1], fmt);
      b = _to8(p[2], fmt);
      a = nc >= 4 ? _to8(p[3], fmt) : 255;
    }
    out[i++] = r;
    out[i++] = g;
    out[i++] = b;
    if (channels == 4) out[i++] = a;
  }
  return RawImage(w, h, channels, out);
}

/// Decodes an image to 8-bit RGB / RGBA. A PNG keeps the mode of its colour
/// type; other formats (JPG, TIFF, BMP, WEBP) are turned upright from their EXIF
/// orientation, like the Python engine.
RawImage decodeImage(InputImage im) {
  try {
    if (isPng(im.bytes)) {
      final hdr = readPngHeader(im.bytes);
      final image = img.PngDecoder().decode(im.bytes, frame: 0);
      if (image == null) throw const FormatException('PNG');
      return _toRaw(image, hdr.channels);
    }
    final dec = img.findDecoderForData(im.bytes);
    var image = dec?.decode(im.bytes, frame: 0);
    if (image == null) throw const FormatException('image');
    image = img.bakeOrientation(image);
    final alpha = image.hasPalette
        ? image.palette!.numChannels >= 4
        : image.numChannels == 2 || image.numChannels >= 4;
    return _toRaw(image, alpha ? 4 : 3);
  } on FogException {
    rethrow;
  } catch (_) {
    throw FogException('unreadable', 'cannot read the image ${im.name}', {'name': im.name});
  }
}

/// PNG (8-bit RGB / RGBA) of `raw`, with a "Nonce" tEXt chunk if `nonce` is given.
Uint8List encodePng(RawImage raw, {String? nonce}) {
  final image = img.Image.fromBytes(
    width: raw.width,
    height: raw.height,
    bytes: raw.pixels.buffer,
    bytesOffset: raw.pixels.offsetInBytes,
    numChannels: raw.channels,
  );
  if (nonce != null) image.textData = {nonceKey: nonce};
  return img.encodePng(image, level: 6);
}

// --------------------------------------------------------------------------
// Fingerprints, canonical order, the pixel run
// --------------------------------------------------------------------------
/// SHA-256 of "MODE:WxH" + the pixels with every red LSB cleared
/// (unchanged by hiding: it gives the same image order to the receiver).
Uint8List fingerprint(RawImage im) {
  final d = SHA256Digest();
  final head = ascii.encode('${im.mode}:${im.width}x${im.height}');
  d.update(head, 0, head.length);
  final ch = im.channels;
  final chunk = Uint8List(ch * 16384);
  final px = im.pixels;
  for (var off = 0; off < px.length; off += chunk.length) {
    final n = (px.length - off) < chunk.length ? px.length - off : chunk.length;
    chunk.setRange(0, n, px, off);
    for (var i = 0; i < n; i += ch) {
      chunk[i] &= 0xfe;
    }
    d.update(chunk, 0, n);
  }
  final out = Uint8List(32);
  d.doFinal(out, 0);
  return out;
}

int _compareBytes(Uint8List a, Uint8List b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) return a[i] - b[i];
  }
  return a.length - b.length;
}

/// Indices of `images` sorted by fingerprint; identical images are rejected.
List<int> canonicalOrder(List<RawImage> images, {void Function(int i)? onImage}) {
  final prints = <Uint8List>[];
  for (var i = 0; i < images.length; i++) {
    prints.add(fingerprint(images[i]));
    onImage?.call(i);
  }
  final order = List<int>.generate(images.length, (i) => i)
    ..sort((a, b) => _compareBytes(prints[a], prints[b]));
  for (var k = 1; k < order.length; k++) {
    if (_compareBytes(prints[order[k - 1]], prints[order[k]]) == 0) {
      throw const FogException('identical_images',
          'two images are identical (ignoring the red LSB); every image in the set must be unique');
    }
  }
  return order;
}

/// Images viewed as one long run of pixels, 1 bit per pixel (red LSB).
class ImageSet {
  final List<RawImage> images;
  final List<int> _starts = [];
  late final int total;

  ImageSet(this.images) {
    var t = 0;
    for (final im in images) {
      _starts.add(t);
      t += im.pixelCount;
    }
    total = t;
  }

  /// (image index, byte index of the red channel)
  (int, int) _locate(int idx) {
    var lo = 0, hi = _starts.length; // bisect_right(starts, idx) - 1
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_starts[mid] <= idx) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final k = lo - 1;
    return (k, (idx - _starts[k]) * images[k].channels);
  }

  void writeBit(int idx, int bit) {
    final (k, o) = _locate(idx);
    final px = images[k].pixels;
    px[o] = (px[o] & 0xfe) | bit;
  }

  int readBit(int idx) {
    final (k, o) = _locate(idx);
    return images[k].pixels[o] & 1;
  }
}
