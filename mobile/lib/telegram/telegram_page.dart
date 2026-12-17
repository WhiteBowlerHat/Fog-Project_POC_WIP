// The "Telegram" side of Hermes: sign-in (and API identifiers in developer
// builds), then the list of chats.
import 'package:material_ui/material_ui.dart';

import '../messaging/chat_list.dart';
import '../messaging/chat_service.dart';
import '../ui/app_state.dart';
import '../ui/strings.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'notifier.dart';
import 'secret_detector.dart';
import 'telegram_service.dart';

class TelegramPage extends StatefulWidget {
  final AppState state;
  final TelegramService service;
  final SecretDetector secrets;
  final MessageNotifier? notifier;

  /// Chat to open once the list is loaded (a tapped notification).
  final int? openChatId;
  const TelegramPage(
      {super.key, required this.state, required this.service, required this.secrets, this.notifier, this.openChatId});

  @override
  State<TelegramPage> createState() => _TelegramPageState();
}

class _TelegramPageState extends State<TelegramPage> {
  final _id = TextEditingController();
  final _hash = TextEditingController();
  final _field = TextEditingController(); // phone, code or password
  bool _busy = false;
  String? _localError;
  TgState? _lastState;

  TelegramService get tg => widget.service;

  @override
  void initState() {
    super.initState();
    tg.addListener(_onService);
    _onService();
  }

  @override
  void dispose() {
    tg.removeListener(_onService);
    for (final c in [_id, _hash, _field]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onService() {
    if (tg.state != _lastState) {
      _lastState = tg.state;
      _field.clear();
      _localError = null;
    }
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _localError = null;
    });
    try {
      await action();
    } on ServiceError catch (e) {
      _localError = e.message;
    } catch (e) {
      _localError = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.state.t;
    final error = _localError ?? tg.error;
    final body = switch (tg.state) {
      TgState.notConfigured => _setup(t),
      TgState.starting || TgState.loggingOut => _waiting(t('tg_starting')),
      TgState.waitPhone =>
        _step(t, t('tg_phone'), t('tg_authorize_text'), TextInputType.phone, false, (v) => tg.sendPhone(v)),
      TgState.waitCode => _step(t, t('tg_code'), t('tg_code_sent', {'phone': tg.codeInfo ?? ''}),
          TextInputType.number, false, (v) => tg.sendCode(v)),
      TgState.waitPassword => _step(t, t('tg_password'),
          (tg.passwordHint ?? '').isEmpty ? null : t('tg_hint', {'hint': tg.passwordHint!}),
          TextInputType.visiblePassword, true, (v) => tg.sendPassword(v)),
      TgState.unsupported => _message(t, t('tg_unsupported')),
      TgState.error => _message(t, t('tg_error', {'error': error ?? ''})),
      TgState.ready => ChatList(
          state: widget.state,
          service: tg,
          secrets: widget.secrets,
          notifier: widget.notifier,
          openChatId: widget.openChatId,
          status: t('tg_connected'),
          emptyText: t('no_chats'),
        ),
    };
    return Column(children: [
      if (error != null && tg.state != TgState.error)
        Container(
          width: double.infinity,
          color: FogColors.error.withValues(alpha: 0.18),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text(t('tg_error', {'error': error}), style: const TextStyle(fontSize: 13)),
        ),
      Expanded(child: body),
    ]);
  }

  Widget _waiting(String text) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(text),
        ]),
      );

  Widget _setup(Strings t) => ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(t('tg_setup_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Text(t('tg_setup_text'), style: const TextStyle(height: 1.4)),
        FieldLabel(t('api_id')),
        FogField(controller: _id, hint: '1234567'),
        FieldLabel(t('api_hash')),
        FogField(controller: _hash, hint: '0123456789abcdef0123456789abcdef', action: TextInputAction.done),
        const SizedBox(height: 22),
        SharpButton(t('save'), icon: Icons.check, primary: true, expand: true, onPressed: _busy
            ? null
            : () {
                final id = int.tryParse(_id.text.trim());
                final hash = _hash.text.trim();
                if (id == null || !RegExp(r'^[0-9a-fA-F]{32}$').hasMatch(hash)) {
                  setState(() => _localError = 'api_id / api_hash');
                  return;
                }
                _run(() => tg.configure(id, hash));
              }),
      ]);

  Widget _step(Strings t, String label, String? info, TextInputType type, bool secret, Future<void> Function(String) send) =>
      ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
        Text(t('tg_login_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        if (info != null) ...[const SizedBox(height: 8), Text(info, style: const TextStyle(color: FogColors.dim, height: 1.4))],
        FieldLabel(label),
        FogField(
          controller: _field,
          secret: secret,
          showLabel: t('show_key'),
          hideLabel: t('hide_key'),
          action: TextInputAction.done,
          keyboard: type,
        ),
        const SizedBox(height: 22),
        SharpButton(t('next'), icon: Icons.arrow_forward, primary: true, expand: true, onPressed: _busy
            ? null
            : () {
                final v = _field.text.trim();
                if (v.isNotEmpty) _run(() => send(v));
              }),
      ]);

  Widget _message(Strings t, String text) => ListView(padding: const EdgeInsets.all(16), children: [
        Text(text, style: const TextStyle(height: 1.4)),
        const SizedBox(height: 18),
        SharpButton(t('retry'), icon: Icons.refresh, onPressed: () => tg.init()),
        const SizedBox(height: 8),
        SharpButton(t('tg_logout'), icon: Icons.logout, danger: true, onPressed: () => _run(tg.logOut)),
      ]);
}
