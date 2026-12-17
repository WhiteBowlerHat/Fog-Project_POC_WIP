// Makes a big photo smaller before hiding a secret in it: a 12-megapixel photo
// is a PNG of 20 to 30 MB, more than an email can carry. The result is an
// ordinary lossless PNG, hidden into like any other image.
import 'dart:isolate';
import 'dart:math';

import 'package:image/image.dart' as img;

import '../engine/fog_engine.dart';
import '../engine/images.dart';

/// `image` with at most `maxPixels` pixels, upright, as a PNG.
InputImage shrinkCover(InputImage image, int maxPixels) {
  final raw = decodeImage(image);
  if (raw.width * raw.height <= maxPixels) return image;
  final source = img.Image.fromBytes(
    width: raw.width,
    height: raw.height,
    bytes: raw.pixels.buffer,
    bytesOffset: raw.pixels.offsetInBytes,
    numChannels: raw.channels,
  );
  final width = max(1, (raw.width * sqrt(maxPixels / (raw.width * raw.height))).floor());
  final height = max(1, min(maxPixels ~/ width, (raw.height * width / raw.width).round()));
  final small = img.copyResize(source, width: width, height: height, interpolation: img.Interpolation.average);
  final (stem, _) = splitName(image.name);
  return InputImage('$stem.png', img.encodePng(small, level: 6));
}

/// The same in the background (a second or two for a big photo).
Future<InputImage> shrinkCoverAside(InputImage image, int maxPixels) =>
    Isolate.run(() => shrinkCover(image, maxPixels));
