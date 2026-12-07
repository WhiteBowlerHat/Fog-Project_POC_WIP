// Encrypt panel: key (twice), switches, file to hide, input images, Encrypt,
// then the result (share the images; the nonce if it is not stored).

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../engine/fog_engine.dart';
import 'app_state.dart';
import 'engine_runner.dart';
import 'images_picker.dart';
import 'output.dart';
import 'theme.dart';
import 'widgets.dart';

class EncryptPage extends StatefulWidget {
  final AppState state;
  const EncryptPage({super.key, required this.state});

  @override
  State<EncryptPage> createState() => _EncryptPageState();
}

class _EncryptPageState extends State<EncryptPage> {
  final _key = TextEditingController();
  final _confirm = TextEditingController();
  bool _storeNonce = true;
  bool _nonNative = false;
  String? _fileName;
  Uint8List? _fileData;
  List<PickedImage> _images = [];
  Map<String, Object?>? _result; // nonce, images, storeNonce

  AppState get s => widget.state;

  Set<String> get _extensions =>
      _nonNative ? extensionsFor(s.conversionFormats) : nativeExtensions;

  @override
  void initState() {
    super.initState();
    s.addListener(_onSettings);
  }

  @override
  void dispose() {
    s.removeListener(_onSettings);
    _key.dispose();
    _confirm.dispose();
    super.dispose();
  }

  /// Settings changed (formats): drop the images whose format is no longer accepted.
  void _onSettings() => _prune();

  void _prune() {
    final exts = _extensions;
    final removed = _images.where((p) => !exts.contains(extensionOf(p.name))).toList();
    if (removed.isEmpty) return;
    setState(() => _images = _images.where((p) => exts.contains(extensionOf(p.name))).toList());
    final t = s.t;
    showFogMessage(context, t('input_images'),
        '${t('reason_format')}\n\n${removed.map((p) => '• ${p.name}').join('\n')}',
        kind: MessageKind.warning);
  }

  int? get _neededBits {
    if (_fileName == null || _fileData == null) return null;
    try {
      return requiredBits(_fileName!, _fileData!.length);
    } catch (_) {
      return null;
    }
  }

  Future<void> _pickFile() async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;
    final bytes = await files.first.readAsBytes();
    setState(() {
      _fileName = files.first.name;
      _fileData = bytes;
      _result = null;
    });
  }

  Future<void> _addImages() async {
    final added = await pickImages(context, s.t, extensions: _extensions, pngOnly: false, current: _images);
    if (added.isNotEmpty) setState(() => _images = [..._images, ...added]);
  }

  Future<void> _encrypt() async {
    final t = s.t;
    FocusScope.of(context).unfocus();
    String? problem;
    if (_key.text.isEmpty) {
      problem = t('enter_key');
    } else if (_key.text != _confirm.text) {
      problem = t('keys_mismatch');
    } else if (_fileData == null) {
      problem = t('missing_file');
    } else if (_images.isEmpty) {
      problem = t('missing_images');
    }
    if (problem != null) {
      await showFogMessage(context, t('encrypt'), problem, kind: MessageKind.warning);
      return;
    }
    final outcome = await runEngineJob(context, t, title: t('progress_encrypt'), job: {
      'op': 'hide',
      'key': _key.text,
      'fileName': _fileName,
      'data': _fileData,
      'images': [for (final p in _images) [p.name, p.bytes]],
      'storeNonce': _storeNonce,
      'extensions': _extensions.toList(),
    });
    if (!mounted) return;
    switch (outcome.kind) {
      case OutcomeKind.cancelled:
        await showFogMessage(context, t('encrypt'), t('encrypt_cancelled'));
      case OutcomeKind.error:
        await showFogMessage(context, t('encrypt'), errorText(t, outcome), kind: MessageKind.error);
      case OutcomeKind.ok:
        setState(() => _result = {...outcome.result, 'storeNonce': _storeNonce});
    }
  }

  /// Saves all the images in one go (Download/Fog/(date-time) on Android).
  Future<void> _saveImages(List<(String, Uint8List)> outputs) async {
    final t = s.t;
    final n = outputs.length;
    try {
      final saved = await saveImages(outputs);
      if (saved == null || !mounted) return;
      final (where, folder) = saved;
      final text = switch (where) {
        SavedIn.downloads => t('saved_downloads', {'n': n, 'folder': folder.split('/').skip(1).join(' › ')}),
        SavedIn.iosFiles => t('saved_ios', {'n': n, 'folder': folder.replaceAll('/', ' › ')}),
        SavedIn.chosen => t('saved_n', {'n': n}),
        SavedIn.other => t('saved_to', {'n': n, 'folder': folder}),
      };
      await showFogMessage(context, t('save_images'), text, selectable: true);
    } catch (e) {
      if (mounted) {
        await showFogMessage(context, t('save_images'), t('save_failed', {'error': '$e'}), kind: MessageKind.error);
      }
    }
  }

  List<(String, Uint8List)> get _outputs => [
        for (final e in _result!['images'] as List) (e[0] as String, e[1] as Uint8List),
      ];

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    final formats = s.conversionFormats.map((f) => formatLabels[f]).join(', ');
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        FieldLabel(t('key')),
        FogField(controller: _key, secret: true, showLabel: t('show_key'), hideLabel: t('hide_key')),
        FieldLabel(t('confirm_key')),
        FogField(
            controller: _confirm,
            secret: true,
            showLabel: t('show_key'),
            hideLabel: t('hide_key'),
            action: TextInputAction.done),
        const SizedBox(height: 8),
        SwitchRow(
            label: t('nonce_in_metadata'),
            value: _storeNonce,
            yes: t('yes'),
            no: t('no'),
            onChanged: (v) => setState(() => _storeNonce = v)),
        SwitchRow(
            label: t('non_native'),
            value: _nonNative,
            yes: t('yes'),
            no: t('no'),
            info: t('non_native_tip', {'formats': formats.isEmpty ? t('no_format') : formats}),
            onChanged: (v) {
              setState(() => _nonNative = v);
              _prune();
            }),
        FieldLabel(t('file_to_hide')),
        Row(children: [
          SharpButton(t('choose'), icon: Icons.attach_file, onPressed: _pickFile),
          const SizedBox(width: 8),
          Expanded(
            child: InfoBox(
              child: _fileName == null
                  ? Text(t('none'), style: const TextStyle(color: Color(0x73FFFFFF)))
                  : Text('$_fileName  ·  ${t.size(_fileData!.length * 8)}', overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
        FieldLabel(t('input_images')),
        ImagesSelector(
          t: t,
          images: _images,
          neededBits: _neededBits,
          onAdd: _addImages,
          onChanged: (l) => setState(() => _images = l),
        ),
        const SizedBox(height: 28),
        SharpButton(t('encrypt'),
            key: const Key('encrypt_button'), icon: Icons.lock_outline, primary: true, expand: true, onPressed: _encrypt),
        if (_result != null) _resultCard(context),
      ],
    );
  }

  Widget _resultCard(BuildContext context) {
    final t = s.t;
    final r = _result!;
    final outputs = _outputs;
    final nonce = r['nonce'] as String;
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(14),
      color: FogColors.panel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.check_circle, color: FogColors.success),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              r['storeNonce'] == true ? t('done', {'n': outputs.length}) : t('done_nonce'),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ]),
        if (r['storeNonce'] != true) ...[
          const SizedBox(height: 10),
          InfoBox(
            trailing: IconButton(
              tooltip: t('copy'),
              icon: const Icon(Icons.copy, size: 20),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: nonce));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('copied'))));
              },
            ),
            child: SelectableText('${t('nonce')} : $nonce'),
          ),
        ],
        const SizedBox(height: 10),
        Text(t('send_hint'), style: const TextStyle(fontSize: 13, color: FogColors.dim)),
        const SizedBox(height: 12),
        Builder(
          builder: (ctx) => SharpButton(t('share_images'),
              icon: Icons.ios_share,
              primary: true,
              expand: true,
              onPressed: () => shareFiles(outputs, mime: 'image/png', origin: shareOrigin(ctx))),
        ),
        const SizedBox(height: 8),
        SharpButton(t('save_images'), icon: Icons.download, expand: true, onPressed: () => _saveImages(outputs)),
      ]),
    );
  }
}
