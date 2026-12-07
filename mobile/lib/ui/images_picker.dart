// Input images of a panel: "+ Add", the information field (capacity and
// whether the file fits, or number of images), and the list to remove some.
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../engine/fog_engine.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

class PickedImage {
  final String name;
  final Uint8List bytes;
  final int width, height;
  const PickedImage(this.name, this.bytes, this.width, this.height);

  int get pixels => width * height;
  bool get large => pixels >= largeImagePixels;
  InputImage get input => InputImage(name, bytes);
}

/// Picks images and checks them. Returns the accepted ones; the refused ones
/// and the very large ones are reported in alerts.
Future<List<PickedImage>> pickImages(BuildContext context, Strings t,
    {required Set<String> extensions, required bool pngOnly, required List<PickedImage> current}) async {
  final files = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: [for (final e in extensions) e.substring(1)],
  );
  if (files.isEmpty) return const [];
  final accepted = <PickedImage>[];
  final refused = <String>[];
  for (final f in files) {
    if (current.any((c) => c.name == f.name) || accepted.any((c) => c.name == f.name)) continue;
    if (!extensions.contains(extensionOf(f.name))) {
      refused.add('• ${f.name} : ${t('reason_format')}');
      continue;
    }
    try {
      final bytes = await f.readAsBytes();
      if (pngOnly && !isPng(bytes)) {
        refused.add('• ${f.name} : ${t('reason_not_png')}');
        continue;
      }
      final (w, h) = imageSize(InputImage(f.name, bytes));
      accepted.add(PickedImage(f.name, bytes, w, h));
    } catch (_) {
      refused.add('• ${f.name} : ${t('reason_unreadable')}');
    }
  }
  if (!context.mounted) return accepted;
  final large = accepted.where((p) => p.large).toList();
  if (large.isNotEmpty) {
    final mem = large.fold<int>(0, (a, p) => a + p.pixels) * bytesPerPixelInMemory * 8;
    await showFogMessage(
        context,
        t('input_images'),
        t('large_images_warning', {
          'mem': t.size(mem),
          'list': [for (final p in large) '• ${p.name} : ${p.width} × ${p.height}'].join('\n'),
        }),
        kind: MessageKind.warning);
  }
  if (refused.isNotEmpty && context.mounted) {
    await showFogMessage(context, t('input_images'), t('images_refused', {'list': refused.join('\n')}),
        kind: MessageKind.warning);
  }
  return accepted;
}

/// "+ Add" and the information field; tapping the field opens the list.
class ImagesSelector extends StatelessWidget {
  final Strings t;
  final List<PickedImage> images;
  final VoidCallback onAdd;
  final void Function(List<PickedImage>) onChanged;
  final int? neededBits; // encryption: bits the file needs (null: no file yet / decryption)
  final bool showCapacity;

  const ImagesSelector({
    super.key,
    required this.t,
    required this.images,
    required this.onAdd,
    required this.onChanged,
    this.neededBits,
    this.showCapacity = true,
  });

  @override
  Widget build(BuildContext context) {
    final capacity = images.fold<int>(0, (a, p) => a + p.pixels);
    final disk = images.fold<int>(0, (a, p) => a + p.bytes.length) * 8;
    final large = images.any((p) => p.large);
    Widget? state;
    String? detail;
    if (images.isNotEmpty && showCapacity && neededBits != null) {
      final need = neededBits!;
      if (need <= capacity) {
        state = Text(t('fits_short'),
            style: const TextStyle(color: FogColors.success, fontWeight: FontWeight.w700));
        detail = t('fits', {'need': t.size(need), 'cap': t.size(capacity)});
      } else {
        state = Text('−${t.size(need - capacity)}',
            style: const TextStyle(color: FogColors.error, fontWeight: FontWeight.w700));
        detail = t('missing',
            {'missing': t.size(need - capacity), 'need': t.size(need), 'cap': t.size(capacity)});
      }
    }
    final summary = images.isEmpty
        ? Text(t('no_sources'), style: const TextStyle(color: Color(0x73FFFFFF)))
        : Text.rich(TextSpan(children: [
            TextSpan(
                text: showCapacity
                    ? t('capacity_short', {'size': t.size(capacity), 'n': images.length})
                    : t('images_short', {'n': images.length, 'size': t.size(disk)})),
            if (large) const TextSpan(text: '  ⚠', style: TextStyle(color: FogColors.warning)),
          ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        SharpButton(t('add'), icon: Icons.add, onPressed: onAdd),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: images.isEmpty ? null : () => _openList(context),
            child: InfoBox(
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                ?state,
                if (images.isNotEmpty) const Icon(Icons.chevron_right, color: FogColors.dim),
              ]),
              child: summary,
            ),
          ),
        ),
      ]),
      if (detail != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(detail, style: const TextStyle(fontSize: 12, color: FogColors.dim)),
        ),
    ]);
  }

  void _openList(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _ImagesSheet(t: t, images: images, onChanged: onChanged, showCapacity: showCapacity),
    );
  }
}

class _ImagesSheet extends StatefulWidget {
  final Strings t;
  final List<PickedImage> images;
  final void Function(List<PickedImage>) onChanged;
  final bool showCapacity;
  const _ImagesSheet({required this.t, required this.images, required this.onChanged, required this.showCapacity});

  @override
  State<_ImagesSheet> createState() => _ImagesSheetState();
}

class _ImagesSheetState extends State<_ImagesSheet> {
  late List<PickedImage> _items = List.of(widget.images);

  void _set(List<PickedImage> items) {
    setState(() => _items = items);
    widget.onChanged(items);
    if (items.isEmpty) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final disk = _items.fold<int>(0, (a, p) => a + p.bytes.length) * 8;
    final cap = _items.fold<int>(0, (a, p) => a + p.pixels);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(t('sources_title'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
                widget.showCapacity
                    ? t('sources_summary_cap', {'images': _items.length, 'size': t.size(disk), 'capacity': t.size(cap)})
                    : t('sources_summary', {'images': _items.length, 'size': t.size(disk)}),
                style: const TextStyle(color: FogColors.dim, fontSize: 13)),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final p = _items[i];
                  return Container(
                    color: FogColors.field,
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Row(children: [
                      const Icon(Icons.image_outlined, color: Colors.white, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                              '${p.width} × ${p.height} · ${t.size(p.bytes.length * 8)}'
                              '${widget.showCapacity ? ' · ${t.size(p.pixels)}' : ''}',
                              style: const TextStyle(fontSize: 12, color: FogColors.dim)),
                          if (p.large)
                            Text(t('large_marker'),
                                style: const TextStyle(fontSize: 12, color: FogColors.warning, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      IconButton(
                        tooltip: t('remove'),
                        icon: const Icon(Icons.delete_outline, color: Colors.white),
                        onPressed: () => _set([..._items]..removeAt(i)),
                      ),
                    ]),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Row(children: [
              SharpButton(t('remove_all'), icon: Icons.delete_outline, danger: true, onPressed: () async {
                if (await confirmFog(context, t('remove_all'), t('remove_all_question'), yes: t('yes'), no: t('no'))) {
                  _set(const []);
                }
              }),
              const Spacer(),
              SharpButton(t('close'), primary: true, onPressed: () => Navigator.pop(context)),
            ]),
          ]),
        ),
      ),
    );
  }
}
