// The "Mail" side of Hermes: signing in to one's own mailbox, then the
// conversations, one per correspondent.
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../messaging/chat_list.dart';
import '../messaging/chat_service.dart';
import '../telegram/notifier.dart';
import '../telegram/secret_detector.dart';
import '../ui/app_state.dart';
import '../ui/strings.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'mail_format.dart';
import 'mail_service.dart';

class MailPage extends StatefulWidget {
  final AppState state;
  final MailService service;
  final SecretDetector secrets;
  final MessageNotifier? notifier;
  final int? openChatId;
  const MailPage(
      {super.key, required this.state, required this.service, required this.secrets, this.notifier, this.openChatId});

  @override
  State<MailPage> createState() => _MailPageState();
}

class _MailPageState extends State<MailPage> {
  final _address = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _imap = TextEditingController();
  final _smtp = TextEditingController();
  bool _busy = false;
  int _visit = 0;
  String? _error;

  MailService get mail => widget.service;

  @override
  void initState() {
    super.initState();
    mail.addListener(_onService);
  }

  @override
  void dispose() {
    mail.removeListener(_onService);
    for (final c in [_address, _password, _name, _imap, _smtp]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onService() {
    if (mounted) setState(() {});
  }

  /// "imap.example.com" or "imap.example.com:993".
  static (String, int)? _server(String text, int port) {
    final m = RegExp(r'^([A-Za-z0-9](?:[A-Za-z0-9.-]{0,251}[A-Za-z0-9])?)(?::(\d{1,5}))?$').firstMatch(text.trim());
    if (m == null || !m.group(1)!.contains('.')) return null;
    final p = int.parse(m.group(2) ?? '$port');
    return p < 1 || p > 65535 ? null : (m.group(1)!.toLowerCase(), p);
  }

  Future<void> _signIn() async {
    final t = widget.state.t;
    final address = normalAddress(_address.text);
    if (address == null) return setState(() => _error = t('mail_bad_address'));
    final provider = providerFor(address);
    var password = _password.text;
    // app passwords are shown in groups of 4 letters, the spaces do not count
    if (RegExp(r'^\s*[a-zA-Z]{4}([ -]?[a-zA-Z]{4}){3}\s*$').hasMatch(password) && provider?.helpUrl != null) {
      password = password.replaceAll(RegExp(provider!.name == 'iCloud' ? r'\s' : r'[\s-]'), '');
    }
    if (password.isEmpty) return setState(() => _error = t('mail_no_password'));
    var servers = provider?.servers;
    if (servers == null) {
      final i = _server(_imap.text, 993), s = _server(_smtp.text, 465);
      if (i == null || s == null) return setState(() => _error = t('mail_bad_server'));
      servers = MailServers(i.$1, s.$1, imapPort: i.$2, smtpPort: s.$2, smtpStartTls: s.$2 != 465);
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await mail.signIn(MailAccount(address: address, name: _name.text.trim(), password: password, servers: servers));
      _password.clear();
    } on ServiceError catch (e) {
      _error = mail.describe(t, e);
    } catch (e) {
      _error = t('mail_error', {'error': '${e.runtimeType}'});
    }
    if (mounted) setState(() => _busy = false);
  }

  /// With Google's own screen: no password to type nor to create.
  Future<void> _google({bool again = false}) async {
    final t = widget.state.t;
    final typed = normalAddress(_address.text);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final done = again
          ? await mail.reconnectGoogle()
          : await mail.signInWithGoogle(
              address: typed != null && providerFor(typed)?.name == 'Gmail' ? typed : null, name: _name.text.trim());
      if (!done) {
        _error = t('mail_google_cancelled');
      } else if (again) {
        _visit++; // the list is read again
      } else {
        _password.clear();
      }
    } on ServiceError catch (e) {
      _error = mail.describe(t, e);
    } catch (e) {
      _error = t('mail_error', {'error': '${e.runtimeType}'});
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _googleButton(Strings t, Key key, {bool again = false}) => _busy
      ? const Center(child: CircularProgressIndicator())
      : SharpButton(t(again ? 'mail_google_reconnect' : 'mail_google'),
          key: key,
          icon: Icons.account_circle_outlined,
          primary: true,
          expand: true,
          onPressed: () => _google(again: again));

  Widget _errorText() => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Text(_error!, key: const Key('mail_form_error'), style: const TextStyle(color: FogColors.error)),
      );

  /// Servers of an address whose provider is not known: the usual names.
  void _onAddress(String _) {
    final a = normalAddress(_address.text);
    if (a != null && providerFor(a) == null) {
      _imap.text = 'imap.${domainOf(a)}';
      _smtp.text = 'smtp.${domainOf(a)}';
    }
    setState(() => _error = null);
  }

  Future<void> _newChat(Future<void> Function(ChatEntry) open) async {
    final added = await showDialog<(String, String)>(
        context: context, builder: (_) => _NewChatDialog(t: widget.state.t));
    if (added == null || !mounted) return;
    final chat = await mail.addContact(added.$1, added.$2);
    if (mounted) await open(chat);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.state.t;
    return switch (mail.state) {
      MailState.starting => const Center(child: CircularProgressIndicator()),
      MailState.signedOut => _form(t),
      MailState.ready => ChatList(
          key: ValueKey('mail_list_$_visit'),
          state: widget.state,
          service: mail,
          secrets: widget.secrets,
          notifier: widget.notifier,
          openChatId: widget.openChatId,
          status: mail.account?.address ?? '',
          emptyText: t('mail_no_chats'),
          header: (_, open) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (mail.googleLost) ...[
              Text(t('mail_google_again'), style: const TextStyle(color: FogColors.warning, height: 1.4)),
              const SizedBox(height: 10),
              _googleButton(t, const Key('mail_google_reconnect'), again: true),
              if (_error != null) _errorText(),
              const SizedBox(height: 12),
            ],
            SharpButton(t('mail_new_chat'),
                key: const Key('mail_new_chat'),
                icon: Icons.edit_outlined,
                primary: !mail.googleLost,
                expand: true,
                onPressed: () => _newChat(open)),
          ]),
        ),
    };
  }

  Widget _form(Strings t) {
    final address = normalAddress(_address.text);
    final provider = address == null ? null : providerFor(address);
    final refused = provider != null && provider.servers == null;
    final unknown = address != null && provider == null;
    final google = mail.google.available;
    final gmail = google && provider?.name == 'Gmail';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('mail_login_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Text(t('mail_login_text'), style: const TextStyle(color: FogColors.dim, height: 1.4)),
      const SizedBox(height: 12),
      // said before signing in: an ordinary email is not a secret
      InfoBox(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.lock_open, size: 20, color: FogColors.warning),
          const SizedBox(width: 10),
          Expanded(child: Text(t('mail_not_encrypted'), style: const TextStyle(fontSize: 13, height: 1.4))),
        ]),
      ),
      FieldLabel(t('mail_name')),
      FogField(key: const Key('mail_name'), controller: _name, hint: t('mail_name_hint')),
      if (google) ...[
        const SizedBox(height: 20),
        if (!gmail) _googleButton(t, const Key('mail_google')),
        if (!gmail && address == null && _error != null) _errorText(),
        const SizedBox(height: 18),
        Text(t('mail_or_other'), textAlign: TextAlign.center, style: const TextStyle(color: FogColors.dim)),
      ],
      FieldLabel(t('mail_address')),
      FogField(
          key: const Key('mail_address'),
          controller: _address,
          hint: 'name@example.com',
          keyboard: TextInputType.emailAddress,
          onChanged: _onAddress),
      if (refused)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(t('mail_provider_refused', {'provider': provider.name}),
              style: const TextStyle(color: FogColors.warning, height: 1.4)),
        )
      else if (gmail) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(t('mail_use_google'), style: const TextStyle(fontSize: 13, color: FogColors.dim, height: 1.4)),
        ),
        _googleButton(t, const Key('mail_google')),
        if (_error != null) _errorText(),
      ] else ...[
        FieldLabel(provider?.helpUrl != null ? t('mail_app_password') : t('mail_password')),
        FogField(
          key: const Key('mail_password'),
          controller: _password,
          secret: true,
          showLabel: t('show_key'),
          hideLabel: t('hide_key'),
          keyboard: TextInputType.visiblePassword,
        ),
        if (provider?.helpKey != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(t(provider!.helpKey!), style: const TextStyle(fontSize: 13, color: FogColors.dim, height: 1.4)),
          ),
        if (provider?.helpUrl != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(t('mail_open_passwords')),
              onPressed: () async {
                try {
                  await launchUrl(Uri.parse(provider!.helpUrl!), mode: LaunchMode.externalApplication);
                } catch (_) {
                  // no browser
                }
              },
            ),
          ),
        if (unknown) ...[
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(t('mail_servers_text'), style: const TextStyle(fontSize: 13, color: FogColors.dim, height: 1.4)),
          ),
          FieldLabel(t('mail_imap')),
          FogField(controller: _imap, hint: 'imap.example.com', keyboard: TextInputType.url),
          FieldLabel(t('mail_smtp')),
          FogField(controller: _smtp, hint: 'smtp.example.com', keyboard: TextInputType.url),
        ],
        // (without an address, the error is already shown under Google's button)
        if (_error != null && !(google && address == null)) _errorText(),
        const SizedBox(height: 22),
        if (_busy)
          const SizedBox.shrink()
        else
          SharpButton(t('mail_sign_in'),
              key: const Key('mail_sign_in'), icon: Icons.login, primary: true, expand: true, onPressed: _signIn),
      ],
      ]),
    );
  }
}

class _NewChatDialog extends StatefulWidget {
  final Strings t;
  const _NewChatDialog({required this.t});

  @override
  State<_NewChatDialog> createState() => _NewChatDialogState();
}

class _NewChatDialogState extends State<_NewChatDialog> {
  final _address = TextEditingController();
  final _name = TextEditingController();

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final address = normalAddress(_address.text);
    return AlertDialog(
      title: Text(t('mail_new_chat')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          FieldLabel(t('mail_their_address')),
          FogField(
              key: const Key('new_chat_address'),
              controller: _address,
              hint: 'name@example.com',
              keyboard: TextInputType.emailAddress,
              onChanged: (_) => setState(() {})),
          FieldLabel(t('mail_their_name')),
          FogField(controller: _name, action: TextInputAction.done),
          const SizedBox(height: 12),
          Text(t('mail_new_chat_text'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
        ]),
      ),
      actions: [
        SharpButton(t('cancel'), icon: Icons.close, onPressed: () => Navigator.pop(context)),
        SharpButton(t('open'),
            key: const Key('new_chat_ok'),
            icon: Icons.check,
            primary: true,
            onPressed: address == null ? null : () => Navigator.pop(context, (address, _name.text))),
      ],
    );
  }
}
