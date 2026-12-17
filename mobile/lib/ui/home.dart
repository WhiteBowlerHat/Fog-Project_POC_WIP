// Home screen: the logo and two buttons, Eole & Achlys (encryption and
// decryption: the wind and the mist) and Hermes (the messenger: Telegram or
// email).
// Settings and Help are in the top corner, "Buy me a coffee" at the bottom.
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'decrypt_page.dart';
import 'encrypt_page.dart';
import '../mail/mail_format.dart' show isMailChat;
import '../mail/mail_page.dart';
import '../mail/mail_service.dart';
import '../messaging/chat_service.dart';
import '../telegram/notifier.dart';
import '../telegram/secret_detector.dart';
import '../telegram/telegram_page.dart';
import '../telegram/telegram_service.dart';
import '../version.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

const repoUrl = 'https://github.com/WhiteBowlerHat/Fog-Project_POC_WIP';
const coffeeUrl = 'http://buymeacoffee.com/WhiteBowlerHat';

/// Apple refuses links to outside payments (tips included) in iPhone apps:
/// the "Buy me a coffee" link is only shown on Android.
bool get showCoffee => Platform.isAndroid;

class Home extends StatefulWidget {
  final AppState state;
  const Home({super.key, required this.state});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  // Telegram and the mail as long as the app: secrets are still detected after
  // leaving Hermes (a counter shows on its button).
  final _telegram = TelegramService();
  late final _secrets = SecretDetector(_telegram);
  final _mail = MailService();
  late final _mailSecrets = SecretDetector(_mail);
  late final _notifier = MessageNotifier(widget.state, [_secrets, _mailSecrets]);
  StreamSubscription<int>? _tapSub;
  bool _permissionAsked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _telegram.addListener(_onSignedIn);
    _mail.addListener(_onSignedIn);
    _startBackground();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _mail.setForeground(state == AppLifecycleState.resumed);

  /// Notifications, and the services the user is signed in to (so that
  /// messages are notified without opening Hermes first).
  Future<void> _startBackground() async {
    final launchChat = await _notifier.init();
    _tapSub = _notifier.taps.listen(_openChat);
    unawaited(_mail.ensureStarted());
    if (await TelegramService.hadSession()) await _telegram.ensureStarted();
    if (launchChat != null) _openChat(launchChat);
  }

  void _onSignedIn() {
    if ((_telegram.state == TgState.ready || _mail.state == MailState.ready) && !_permissionAsked) {
      _permissionAsked = true;
      _notifier.askPermission();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _telegram.removeListener(_onSignedIn);
    _mail.removeListener(_onSignedIn);
    _tapSub?.cancel();
    _notifier.dispose();
    _secrets.dispose();
    _mailSecrets.dispose();
    _telegram.dispose();
    _mail.dispose();
    super.dispose();
  }

  /// A tapped notification: Hermes, then the chat.
  void _openChat(int chatId) {
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    _openHermes(openChatId: chatId);
  }

  Future<void> _openCoffee() async {
    try {
      await launchUrl(Uri.parse(coffeeUrl), mode: LaunchMode.externalApplication);
    } catch (_) {
      // no browser
    }
  }

  void _openCrypto() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CryptoScreen(state: widget.state)));

  void _openHermes({int? openChatId}) {
    if (openChatId != null) widget.state.hermesMail = isMailChat(openChatId);
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HermesScreen(
        state: widget.state,
        telegram: _telegram,
        telegramSecrets: _secrets,
        mail: _mail,
        mailSecrets: _mailSecrets,
        notifier: _notifier,
        openChatId: openChatId,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.state, _secrets, _mailSecrets]),
      builder: (context, _) {
        final t = widget.state.t;
        final unread = _secrets.unreadTotal + _mailSecrets.unreadTotal;
        return Scaffold(
          body: SafeArea(
            child: Column(children: [
              Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, right: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                        tooltip: t('settings'),
                        icon: const Icon(Icons.settings, size: 26),
                        onPressed: () => _settings(context)),
                    IconButton(
                        tooltip: t('help'),
                        icon: const Icon(Icons.help_outline, size: 26),
                        onPressed: () => _help(context)),
                  ]),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Image.asset('assets/logo.png',
                            height: 84, color: Colors.white, colorBlendMode: BlendMode.srcIn, semanticLabel: 'Fog'),
                        const SizedBox(height: 14),
                        Text(t('tagline'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xBEFFFFFF), fontSize: 14)),
                        const SizedBox(height: 48),
                        _MenuButton(
                          key: const Key('menu_crypto'),
                          title: 'Eole & Achlys',
                          subtitle: t('menu_crypto'),
                          icon: Icons.air,
                          onTap: _openCrypto,
                        ),
                        const SizedBox(height: 16),
                        _MenuButton(
                          key: const Key('menu_hermes'),
                          title: 'Hermes',
                          subtitle: t('menu_hermes'),
                          icon: Icons.forum_outlined,
                          badge: unread,
                          onTap: _openHermes,
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              if (showCoffee)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Column(children: [
                    Text(t('coffee_question'), style: const TextStyle(fontSize: 13, color: FogColors.dim)),
                    InkWell(
                      key: const Key('coffee'),
                      onTap: _openCoffee,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.local_cafe_outlined, size: 18, color: FogColors.accent),
                          const SizedBox(width: 6),
                          Text(t('coffee_link'),
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: FogColors.accent,
                                  decoration: TextDecoration.underline,
                                  decorationColor: FogColors.accent)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Version $appVersion', style: const TextStyle(fontSize: 11, color: Color(0x50FFFFFF))),
              ),
            ]),
          ),
        );
      },
    );
  }

  void _settings(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true, // as tall as needed (scrolls on small screens)
      builder: (ctx) => ListenableBuilder(
        listenable: widget.state,
        builder: (ctx, _) {
          final s = widget.state;
          final t = s.t;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(t('settings'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                const SizedBox(height: 14),
                Row(children: [
                  const Icon(Icons.language, size: 22),
                  const SizedBox(width: 10),
                  Text(t('language'), style: const TextStyle(fontSize: 15)),
                ]),
                const SizedBox(height: 8),
                for (final e in languages.entries)
                  _Option(
                    label: e.value,
                    selected: s.language == e.key,
                    onTap: () async {
                      if (s.language == e.key) return;
                      if (await confirmFog(ctx, t('language'), '${t('language')} → ${e.value} ?',
                          yes: t('yes'), no: t('no'))) {
                        s.language = e.key; // the whole interface is redrawn in the new language
                      }
                    },
                  ),
                const SizedBox(height: 16),
                Row(children: [
                  const Icon(Icons.image_outlined, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t('conversion'), style: const TextStyle(fontSize: 15))),
                ]),
                Padding(
                  padding: const EdgeInsets.only(left: 32, top: 2, bottom: 6),
                  child: Text(t('conversion_hint'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
                ),
                for (final f in formatLabels.keys)
                  Padding(
                    padding: const EdgeInsets.only(left: 32, bottom: 6),
                    child: Container(
                      color: FogColors.field,
                      padding: const EdgeInsets.only(left: 12),
                      child: Row(children: [
                        Expanded(child: Text(formatLabels[f]!)),
                        Switch(value: s.formatEnabled(f), onChanged: (v) => s.setFormat(f, v)),
                      ]),
                    ),
                  ),
                const SizedBox(height: 16),
                Row(children: [
                  const Icon(Icons.history, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t('decrypt_window'), style: const TextStyle(fontSize: 15))),
                ]),
                Padding(
                  padding: const EdgeInsets.only(left: 32, top: 2, bottom: 6),
                  child: Text(t('decrypt_window_hint'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
                ),
                for (final h in decryptWindows)
                  _Option(
                    key: Key('window_$h'),
                    label: t('window_$h'),
                    selected: s.decryptWindowHours == h,
                    onTap: () => s.decryptWindowHours = h,
                  ),
                const SizedBox(height: 16),
                Row(children: [
                  const Icon(Icons.notifications_none, size: 22),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t('notifications'), style: const TextStyle(fontSize: 15))),
                  Switch(
                    key: const Key('notifications'),
                    value: s.notifications,
                    onChanged: (v) {
                      s.notifications = v;
                      if (v) _notifier.askPermission();
                    },
                  ),
                ]),
                Padding(
                  padding: const EdgeInsets.only(left: 32, bottom: 6),
                  child: Text(t('notifications_hint'), style: const TextStyle(fontSize: 12, color: FogColors.dim)),
                ),
              ]),
            ),
          );
        },
      ),
    );
  }

  void _help(BuildContext context) {
    final t = widget.state.t;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.85),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            children: [
              Text(t('how_to'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 12),
              _HelpItem(Icons.lock_outline, t('how_encrypt')),
              _HelpItem(Icons.lock_open, t('how_decrypt')),
              _HelpItem(Icons.warning_amber_rounded, t('how_tips'), color: FogColors.warning),
              const SizedBox(height: 18),
              Text(t('about'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Text(t('about_text'), style: const TextStyle(height: 1.35)),
              const SizedBox(height: 12),
              Text(t('source_code'), style: const TextStyle(color: FogColors.dim)),
              const SizedBox(height: 4),
              InfoBox(
                trailing: IconButton(
                  tooltip: t('copy'),
                  icon: const Icon(Icons.copy, size: 20),
                  onPressed: () {
                    Clipboard.setData(const ClipboardData(text: repoUrl));
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('copied'))));
                  },
                ),
                child: const SelectableText(repoUrl, style: TextStyle(decoration: TextDecoration.underline)),
              ),
              const SizedBox(height: 10),
              Text('Version $appVersion', style: const TextStyle(fontSize: 12, color: FogColors.dim)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One half of [Encrypt | Decrypt] or [Telegram | Mail]: blue when selected.
class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final int badge; // secrets not read yet
  const _ModeTab(this.label, this.icon, this.selected, this.onTap, {super.key, this.badge = 0});

  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            height: 46,
            color: selected ? FogColors.accent : FogColors.button,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 17, color: Colors.white),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
              ),
              if (badge > 0) ...[
                const SizedBox(width: 8),
                const Icon(Icons.lock, size: 13),
                const SizedBox(width: 2),
                Text('$badge', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
              ],
            ]),
          ),
        ),
      );
}

class _Option extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Option({super.key, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 32, bottom: 6),
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: FogColors.field,
              border: Border.all(color: selected ? FogColors.accent : FogColors.border),
            ),
            child: Row(children: [
              Icon(selected ? Icons.check : null, size: 18),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(fontWeight: selected ? FontWeight.w600 : FontWeight.normal)),
            ]),
          ),
        ),
      );
}

class _HelpItem extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _HelpItem(this.icon, this.text, {this.color = Colors.white});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
        ]),
      );
}

/// A big button of the home screen.
class _MenuButton extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  final int badge;
  final VoidCallback onTap;
  const _MenuButton(
      {super.key, required this.title, required this.subtitle, required this.icon, this.badge = 0, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '$title. $subtitle',
        excludeSemantics: true,
        child: Material(
          color: FogColors.button,
          child: InkWell(
            onTap: onTap,
            splashColor: FogColors.accent.withValues(alpha: 0.35),
            child: Container(
              constraints: const BoxConstraints(minHeight: 92),
              decoration: const BoxDecoration(border: Border(left: BorderSide(color: FogColors.accent, width: 4))),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(children: [
                Icon(icon, size: 30, color: FogColors.accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: const TextStyle(fontSize: 13, color: FogColors.dim)),
                  ]),
                ),
                if (badge > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    color: FogColors.accent,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock, size: 13),
                      const SizedBox(width: 4),
                      Text('$badge', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  )
                else
                  const Icon(Icons.chevron_right, color: FogColors.dim),
              ]),
            ),
          ),
        ),
      );
}

/// Eole & Achlys: [Encrypt | Decrypt], each panel keeps its contents when
/// switching.
class CryptoScreen extends StatefulWidget {
  final AppState state;
  const CryptoScreen({super.key, required this.state});

  @override
  State<CryptoScreen> createState() => _CryptoScreenState();
}

class _CryptoScreenState extends State<CryptoScreen> {
  int _panel = 0; // 0 encrypt, 1 decrypt

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.state,
        builder: (context, _) {
          final t = widget.state.t;
          return Scaffold(
            appBar: AppBar(
              backgroundColor: FogColors.banner,
              foregroundColor: Colors.white,
              title: const Text('Eole & Achlys'),
            ),
            body: SafeArea(
              top: false,
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(children: [
                    Expanded(child: _ModeTab(t('encrypt'), Icons.lock_outline, _panel == 0, () => setState(() => _panel = 0))),
                    Expanded(child: _ModeTab(t('decrypt'), Icons.lock_open, _panel == 1, () => setState(() => _panel = 1))),
                  ]),
                ),
                Expanded(
                  child: IndexedStack(index: _panel, children: [
                    EncryptPage(state: widget.state),
                    DecryptPage(state: widget.state),
                  ]),
                ),
              ]),
            ),
          );
        },
      );
}

/// Hermes: [Telegram | Mail], each with its own sign-in, chats and log-out.
class HermesScreen extends StatefulWidget {
  final AppState state;
  final TelegramService telegram;
  final SecretDetector telegramSecrets;
  final MailService mail;
  final SecretDetector mailSecrets;
  final MessageNotifier? notifier;
  final int? openChatId; // a tapped notification
  const HermesScreen({
    super.key,
    required this.state,
    required this.telegram,
    required this.telegramSecrets,
    required this.mail,
    required this.mailSecrets,
    this.notifier,
    this.openChatId,
  });

  @override
  State<HermesScreen> createState() => _HermesScreenState();
}

class _HermesScreenState extends State<HermesScreen> {
  static const _signedIn = {TgState.ready, TgState.waitCode, TgState.waitPassword, TgState.unsupported};

  late bool _mail = widget.state.hermesMail;
  late int? _open = widget.openChatId; // opened once, not again when changing sides

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// A service only starts once its side is shown.
  void _start() => _mail ? widget.mail.ensureStarted() : widget.telegram.ensureStarted();

  void _show(bool mail) {
    if (mail == _mail) return;
    setState(() {
      _mail = mail;
      _open = null;
    });
    widget.state.hermesMail = mail;
    _start();
  }

  Future<void> _logOut() async {
    final t = widget.state.t;
    final ChatService service = _mail ? widget.mail : widget.telegram;
    final (title, question) =
        _mail ? (t('mail_logout'), t('mail_logout_question')) : (t('tg_logout'), t('tg_logout_question'));
    final mail = _mail;
    if (!await confirmFog(context, title, question, yes: t('yes'), no: t('no'))) return;
    try {
      await (mail ? widget.mail.signOut() : widget.telegram.logOut());
    } on ServiceError catch (e) {
      if (mounted) await showFogMessage(context, title, service.describe(t, e), kind: MessageKind.error);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [widget.state, widget.telegram, widget.mail, widget.telegramSecrets, widget.mailSecrets]),
        builder: (context, _) {
          final t = widget.state.t;
          final signedIn =
              _mail ? widget.mail.state == MailState.ready : _signedIn.contains(widget.telegram.state);
          final open = _open;
          return Scaffold(
            appBar: AppBar(
              backgroundColor: FogColors.banner,
              foregroundColor: Colors.white,
              title: const Text('Hermes'),
              actions: [
                if (signedIn)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextButton.icon(
                      key: Key(_mail ? 'mail_logout' : 'tg_logout'),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      icon: const Icon(Icons.logout, size: 20),
                      label: Text(t('logout_short')),
                      onPressed: _logOut,
                    ),
                  ),
              ],
            ),
            body: SafeArea(
              top: false,
              child: Column(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Row(children: [
                    Expanded(
                      child: _ModeTab('Telegram', Icons.send_outlined, !_mail, () => _show(false),
                          key: const Key('hermes_telegram'), badge: widget.telegramSecrets.unreadTotal),
                    ),
                    Expanded(
                      child: _ModeTab(t('mail'), Icons.mail_outline, _mail, () => _show(true),
                          key: const Key('hermes_mail'), badge: widget.mailSecrets.unreadTotal),
                    ),
                  ]),
                ),
                Expanded(
                  child: _mail
                      ? MailPage(
                          state: widget.state,
                          service: widget.mail,
                          secrets: widget.mailSecrets,
                          notifier: widget.notifier,
                          openChatId: open != null && isMailChat(open) ? open : null)
                      : TelegramPage(
                          state: widget.state,
                          service: widget.telegram,
                          secrets: widget.telegramSecrets,
                          notifier: widget.notifier,
                          openChatId: open != null && !isMailChat(open) ? open : null),
                ),
              ]),
            ),
          );
        },
      );
}
