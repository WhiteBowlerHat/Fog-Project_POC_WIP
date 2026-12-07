// Results: share files with the phone's share menu (which also offers "Save to
// Files", Drive, mail...), or save one file where the user chooses.
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:flutter/widgets.dart' show BuildContext, Offset, Rect, RenderBox;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Where the share menu points to (needed on iPad): the widget of `context`.
Rect? shareOrigin(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Writes the files to a new temporary folder and opens the share menu.
Future<void> shareFiles(List<(String, Uint8List)> files,
    {String mime = 'application/octet-stream', Rect? origin}) async {
  final tmp = await getTemporaryDirectory();
  final dir = Directory('${tmp.path}/fog_${DateTime.now().millisecondsSinceEpoch}');
  await dir.create(recursive: true);
  final xfiles = <XFile>[];
  for (final (name, bytes) in files) {
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    xfiles.add(XFile(f.path, mimeType: mime, name: name));
  }
  await SharePlus.instance.share(ShareParams(files: xfiles, sharePositionOrigin: origin));
}

const _storage = MethodChannel('fog/storage');

String _stamp() {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${n.year}-${two(n.month)}-${two(n.day)}_${two(n.hour)}-${two(n.minute)}-${two(n.second)}';
}

/// Where saveImages put the images.
enum SavedIn { downloads, iosFiles, chosen, other }

/// Saves the images byte for byte, in one go, in a new folder Fog/(date-time):
/// * Android 10+: Download/Fog/(date-time)/ (MediaStore, no permission);
/// * iOS: the app's folder, shown in Files > On My iPhone > Fog;
/// * Android 7 to 9: one save dialog per image (places chosen by the user).
/// Returns (where, folder), or null if cancelled.
Future<(SavedIn, String)?> saveImages(List<(String, Uint8List)> files) async {
  final folder = 'Fog/${_stamp()}';
  if (Platform.isAndroid) {
    try {
      final path = await _storage.invokeMethod<String>('saveToDownloads', {
        'folder': folder,
        'files': [for (final (name, bytes) in files) {'name': name, 'bytes': bytes, 'mime': 'image/png'}],
      });
      return (SavedIn.downloads, path ?? folder);
    } on PlatformException catch (e) {
      if (e.code != 'unsupported') rethrow;
      for (final (name, bytes) in files) {
        if (await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'image/png') == null) {
          return null;
        }
      }
      return (SavedIn.chosen, '');
    }
  }
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory('${docs.path}/$folder');
  await dir.create(recursive: true);
  for (final (name, bytes) in files) {
    await File('${dir.path}/$name').writeAsBytes(bytes, flush: true);
  }
  return Platform.isIOS ? (SavedIn.iosFiles, folder) : (SavedIn.other, dir.path);
}

/// Lets the user choose where to save one file. Returns false if cancelled.
Future<bool> saveFile(String name, Uint8List bytes) async {
  final uri = await FilePicker.saveFile(fileName: name, bytes: bytes);
  return uri != null;
}

/// Removes the temporary folders of previous shares (called at start-up).
Future<void> cleanTemporaryShares() async {
  try {
    final tmp = await getTemporaryDirectory();
    await for (final e in tmp.list()) {
      if (e is Directory && e.path.split(Platform.pathSeparator).last.startsWith('fog_')) {
        await e.delete(recursive: true);
      }
    }
  } catch (_) {
    // nothing to clean, or not allowed: ignored
  }
}
