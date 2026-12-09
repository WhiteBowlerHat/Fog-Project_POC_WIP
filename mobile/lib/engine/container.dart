// The .fog file: one message = one file, sent as a document (Telegram,
// WhatsApp, mail...). It is a ZIP archive without compression (the PNGs are
// already compressed) holding:
//   manifest.json   {"format": "fog", "version": 1, "nonce": "<base64>",
//                    "images": ["a.png", "b.png", ...]}
//   a.png, b.png... the images produced by hide()
// The set is always complete (no image missing or added) and the nonce travels
// with it, even if a platform strips the PNG metadata. Any ZIP tool can open it.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'fog_engine.dart';

const fogExtension = '.fog';
const _manifestName = 'manifest.json';
const _maxUnpackedBytes = 1 << 30; // 1 GB: refuses absurd archives

class FogPackage {
  final List<InputImage> images;
  final String? nonce;
  const FogPackage(this.images, this.nonce);
}

/// The .fog file of a hide() result.
Uint8List packFog(HideResult result) {
  final archive = Archive();
  final manifest = utf8.encode(jsonEncode({
    'format': 'fog',
    'version': 1,
    'nonce': result.nonce,
    'images': [for (final o in result.images) o.name],
  }));
  archive.add(ArchiveFile.noCompress(_manifestName, manifest.length, manifest));
  for (final o in result.images) {
    archive.add(ArchiveFile.noCompress(o.name, o.png.length, o.png));
  }
  return ZipEncoder().encodeBytes(archive);
}

FogException _bad([String detail = '']) =>
    FogException('bad_container', 'not a valid .fog file${detail.isEmpty ? '' : ' ($detail)'}');

/// Images and nonce of a .fog file.
FogPackage unpackFog(Uint8List bytes) {
  Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw _bad('not a ZIP archive');
  }
  final files = {for (final f in archive.files) if (f.isFile) f.name: f};
  if (files.values.fold<int>(0, (a, f) => a + f.size) > _maxUnpackedBytes) throw _bad('too large');
  final manifestFile = files[_manifestName];
  if (manifestFile == null) throw _bad('no manifest');
  Map<String, dynamic> manifest;
  try {
    manifest = jsonDecode(utf8.decode(manifestFile.readBytes() ?? const [])) as Map<String, dynamic>;
  } catch (_) {
    throw _bad('unreadable manifest');
  }
  if (manifest['format'] != 'fog') throw _bad('unknown format');
  final version = manifest['version'];
  if (version is! int || version > 1) throw _bad('unsupported version $version');
  final names = manifest['images'];
  if (names is! List || names.isEmpty) throw _bad('no images');
  final images = <InputImage>[];
  for (final n in names) {
    final f = n is String ? files[n] : null;
    final data = f?.readBytes();
    if (f == null || data == null) throw _bad('missing image $n');
    images.add(InputImage(n as String, data));
  }
  final nonce = manifest['nonce'];
  return FogPackage(images, nonce is String && nonce.isNotEmpty ? nonce : null);
}
