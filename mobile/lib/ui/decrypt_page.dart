// Decrypt panel: key, optional nonce, the received images, Decrypt, then the
// recovered file (save it or share it).
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../engine/fog_engine.dart' show nativeExtensions;
import 'app_state.dart';
import 'engine_runner.dart';
import 'images_picker.dart';
import 'output.dart';
import 'theme.dart';
import 'widgets.dart';

class DecryptPage extends StatefulWidget {
  final AppState state;
  const DecryptPage({super.key, required this.state});

  @override
  State<DecryptPage> createState() => _DecryptPageState();
}

class _DecryptPageState extends State<DecryptPage> {
  final _key = TextEditingController();
  final _nonce = TextEditingController();
  List<PickedImage> _images = [];
  (String, Uint8List)? _result;

  AppState get s => widget.state;

  @override
  void dispose() {
    _key.dispose();
    _nonce.dispose();
    super.dispose();
  }

  Future<void> _addImages() async {
    final added =
        await pickImages(context, s.t, extensions: nativeExtensions, pngOnly: true, current: _images);
    if (added.isNotEmpty) setState(() => _images = [..._images, ...added]);
  }

  Future<void> _decrypt() async {
    final t = s.t;
    FocusScope.of(context).unfocus();
    String? problem;
    if (_key.text.isEmpty) {
      problem = t('enter_key');
    } else if (_images.isEmpty) {
      problem = t('missing_images');
    }
    if (problem != null) {
      await showFogMessage(context, t('decrypt'), problem, kind: MessageKind.warning);
      return;
    }
    final outcome = await runEngineJob(context, t, title: t('progress_decrypt'), job: {
      'op': 'recover',
      'key': _key.text,
      'images': [for (final p in _images) [p.name, p.bytes]],
      'nonce': _nonce.text.trim().isEmpty ? null : _nonce.text.trim(),
    });
    if (!mounted) return;
    switch (outcome.kind) {
      case OutcomeKind.cancelled:
        await showFogMessage(context, t('decrypt'), t('decrypt_cancelled'));
      case OutcomeKind.error:
        await showFogMessage(context, t('decrypt'), errorText(t, outcome), kind: MessageKind.error);
      case OutcomeKind.ok:
        setState(() => _result =
            (outcome.result['fileName'] as String, outcome.result['data'] as Uint8List));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = s.t;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        FieldLabel(t('key')),
        FogField(controller: _key, secret: true, showLabel: t('show_key'), hideLabel: t('hide_key')),
        FieldLabel(t('nonce')),
        FogField(controller: _nonce, hint: t('nonce_optional'), action: TextInputAction.done),
        FieldLabel(t('input_images')),
        ImagesSelector(
          t: t,
          images: _images,
          showCapacity: false,
          onAdd: _addImages,
          onChanged: (l) => setState(() => _images = l),
        ),
        const SizedBox(height: 28),
        SharpButton(t('decrypt'),
            key: const Key('decrypt_button'), icon: Icons.lock_open, primary: true, expand: true, onPressed: _decrypt),
        if (_result != null) _resultCard(context),
      ],
    );
  }

  Widget _resultCard(BuildContext context) {
    final t = s.t;
    final (name, data) = _result!;
    return Container(
      margin: const EdgeInsets.only(top: 20),
      padding: const EdgeInsets.all(14),
      color: FogColors.panel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.check_circle, color: FogColors.success),
          const SizedBox(width: 8),
          Expanded(
            child: Text(t('recovered', {'name': name, 'size': t.size(data.length * 8)}),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ]),
        const SizedBox(height: 12),
        SharpButton(t('save_file'), icon: Icons.download, primary: true, expand: true, onPressed: () async {
          if (await saveFile(name, data) && context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('saved'))));
          }
        }),
        const SizedBox(height: 8),
        Builder(
          builder: (ctx) => SharpButton(t('share_file'),
              icon: Icons.ios_share, expand: true, onPressed: () => shareFiles([(name, data)], origin: shareOrigin(ctx))),
        ),
      ]),
    );
  }
}
