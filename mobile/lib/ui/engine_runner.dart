// Runs the engine in a background isolate (the interface never freezes) with a
// progress alert: stage, bar, percentage and Cancel (until writing starts).
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../engine/fog_engine.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

enum OutcomeKind { ok, error, cancelled }

class JobOutcome {
  final OutcomeKind kind;
  final Map<String, Object?> result; // ok
  final String code; // error
  final String message;
  final Map<String, Object> args;
  const JobOutcome(this.kind, {this.result = const {}, this.code = '', this.message = '', this.args = const {}});
}

List<InputImage> _images(Object? list) => [
      for (final e in list as List) InputImage(e[0] as String, e[1] as Uint8List),
    ];

/// Runs a job ("hide" or "recover") with the engine; the result as a map.
Map<String, Object?> executeJob(Map<String, Object?> job, [Progress? progress]) {
  if (job['op'] == 'hide') {
    final r = hide(
      key: job['key'] as String,
      fileName: job['fileName'] as String,
      data: job['data'] as Uint8List,
      images: _images(job['images']),
      storeNonce: job['storeNonce'] as bool,
      extensions: (job['extensions'] as List).cast<String>().toSet(),
      progress: progress,
    );
    return {
      'nonce': r.nonce,
      'bytes': r.embeddedBytes,
      'images': [for (final o in r.images) [o.name, o.png]],
    };
  }
  final r = recover(
    key: job['key'] as String,
    images: _images(job['images']),
    nonce: job['nonce'] as String?,
    progress: progress,
  );
  return {'fileName': r.fileName, 'data': r.data};
}

/// Runs a job in a background isolate, without any alert (messages of a
/// conversation). Throws the engine's FogException.
Future<Map<String, Object?>> runEngineQuietly(Map<String, Object?> job) =>
    Isolate.run(() => executeJob(job));

void _entry(List<Object?> init) {
  final port = init[0] as SendPort;
  final job = init[1] as Map<String, Object?>;
  void progress(String stage, double f) => port.send(['p', stage, f]);
  try {
    port.send(['ok', executeJob(job, progress)]);
  } on FogException catch (e) {
    port.send(['err', e.code, e.message, e.args]);
  } on OutOfMemoryError {
    port.send(['err', 'memory', 'not enough memory', <String, Object>{}]);
  } catch (e) {
    port.send(['err', 'unexpected', e.toString(), <String, Object>{}]);
  }
}

/// Runs `job` (see _entry) in a background isolate behind a progress alert.
Future<JobOutcome> runEngineJob(BuildContext context, Strings t,
    {required String title, required Map<String, Object?> job}) async {
  final rp = ReceivePort();
  final iso = await Isolate.spawn(_entry, [rp.sendPort, job]);
  if (!context.mounted) {
    iso.kill(priority: Isolate.immediate);
    rp.close();
    return const JobOutcome(OutcomeKind.cancelled);
  }
  final outcome = await showDialog<JobOutcome>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProgressDialog(title: title, port: rp, isolate: iso, t: t),
  );
  rp.close();
  return outcome ?? const JobOutcome(OutcomeKind.cancelled);
}

class _ProgressDialog extends StatefulWidget {
  final String title;
  final ReceivePort port;
  final Isolate isolate;
  final Strings t;
  const _ProgressDialog({required this.title, required this.port, required this.isolate, required this.t});

  @override
  State<_ProgressDialog> createState() => _ProgressDialogState();
}

class _ProgressDialogState extends State<_ProgressDialog> {
  late final StreamSubscription<Object?> _sub;
  String _stage = 'load';
  double _fraction = 0;
  bool _cancelling = false;

  bool get _writing => _stage == 'save' || _stage == 'write';

  @override
  void initState() {
    super.initState();
    _sub = widget.port.listen((msg) {
      final m = msg as List;
      if (m[0] == 'p') {
        if (!_cancelling) {
          setState(() {
            _stage = m[1] as String;
            _fraction = (m[2] as num).toDouble();
          });
        }
      } else if (m[0] == 'ok') {
        _close(JobOutcome(OutcomeKind.ok, result: (m[1] as Map).cast<String, Object?>()));
      } else {
        _close(JobOutcome(OutcomeKind.error,
            code: m[1] as String, message: m[2] as String, args: (m[3] as Map).cast<String, Object>()));
      }
    });
  }

  void _close(JobOutcome o) {
    if (mounted) Navigator.of(context).pop(o);
  }

  void _cancel() {
    if (_writing || _cancelling) return;
    setState(() => _cancelling = true);
    widget.isolate.kill(priority: Isolate.immediate);
    _close(const JobOutcome(OutcomeKind.cancelled));
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel(); // Back button = Cancel
      },
      child: AlertDialog(
        title: Text(widget.title),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_cancelling ? t('cancelling') : t('stage_$_stage')),
          const SizedBox(height: 14),
          Stack(alignment: Alignment.center, children: [
            SizedBox(
              height: 22,
              child: LinearProgressIndicator(value: _fraction, borderRadius: BorderRadius.zero),
            ),
            Text('${(_fraction * 100).round()} %',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
          ]),
          if (_writing)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(t('no_cancel_while_saving'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
            ),
        ]),
        actions: [
          SharpButton(t('cancel'), icon: Icons.close, danger: true, onPressed: _writing || _cancelling ? null : _cancel),
        ],
      ),
    );
  }
}

/// Translated message of an engine error.
String errorText(Strings t, JobOutcome o) {
  if (o.code == 'unexpected') return t('unexpected_error', {'error': o.message});
  final key = 'err_${o.code}';
  final text = t(key, o.args);
  return text == key ? o.message : text;
}
