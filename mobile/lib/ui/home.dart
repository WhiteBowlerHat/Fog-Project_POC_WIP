// Home screen: the logo and two buttons, Eole & Achlys (encryption and
// decryption: the wind and the mist) and Hermes (the messenger: Telegram).
// Settings and Help are in the top corner, "Buy me a coffee" at the bottom.
import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_state.dart';
import 'decrypt_page.dart';
import 'encrypt_page.dart';
import '../telegram/notifier.dart';
import '../telegram/push.dart';
import '../telegram/secret_detector.dart';
import '../telegram/telegram_page.dart';
import '../telegram/telegram_service.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

const repoUrl = 'https://github.com/WhiteBowlerHat/Fog-Project_POC_WIP';
const version = 'Version M_0.0.1'; // M = mobile (the PC version is C_x.y.z)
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

class _HomeState extends State<Home> {
  // Telegram lives as long as the app: secrets are still detected after
  // leaving Hermes (a counter shows on its button).
  final _telegram = TelegramService();
  late final _secrets = SecretDetector(_telegram);
  late final _notifier = MessageNotifier(widget.state, _telegram, _secrets);
  late final _push = PushSetup(_telegram);
  StreamSubscription<int>? _tapSub;
  bool _permissionAsked = false;

  @override
  void initState() {
    super.initState();
    _telegram.addListener(_onTelegram);
    _startBackground();
  }

  /// Notifications, and Telegram itself if the user is signed in (so that
  /// messages are notified without opening Hermes first).
  Future<void> _startBackground() async {
    final launchChat = await _notifier.init();
    _tapSub = _notifier.taps.listen(_openChat);
    await _push.init(); // Android: notifications even when the app is closed
    if (await TelegramService.hadSession()) await _telegram.ensureStarted();
    if (launchChat != null) _openChat(launchChat);
  }

  void _onTelegram() {
    if (_telegram.state == TgState.ready && !_permissionAsked) {
      _permissionAsked = true;
      _notifier.askPermission();
    }
  }

  @override
  void dispose() {
    _telegram.removeListener(_onTelegram);
    _tapSub?.cancel();
    _push.dispose();
    _notifier.dispose();
    _secrets.dispose();
    _telegram.dispose();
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
    _telegram.ensureStarted(); // TDLib starts with Hermes the first time
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => HermesScreen(
          state: widget.state, service: _telegram, secrets: _secrets, notifier: _notifier, openChatId: openChatId),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.state, _secrets]),
      builder: (context, _) {
        final t = widget.state.t;
        final unread = _secrets.unreadTotal;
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
              const Padding(
                padding: EdgeInsets.only(bottom: 6),
                child: Text(version, style: TextStyle(fontSize: 11, color: Color(0x50FFFFFF))),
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
              const Text(version, style: TextStyle(fontSize: 12, color: FogColors.dim)),
            ],
          ),
        ),
      ),
    );
  }
}

/// One half of [Encrypt | Decrypt]: blue when selected.
class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  const _ModeTab(this.label, this.icon, this.selected, this.onTap);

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

/// Hermes: the Telegram messaging, with a button to log out of Telegram.
class HermesScreen extends StatelessWidget {
  final AppState state;
  final TelegramService service;
  final SecretDetector secrets;
  final MessageNotifier? notifier;
  final int? openChatId; // a tapped notification
  const HermesScreen(
      {super.key, required this.state, required this.service, required this.secrets, this.notifier, this.openChatId});

  static const _signedIn = {TgState.ready, TgState.waitCode, TgState.waitPassword, TgState.unsupported};

  Future<void> _logOut(BuildContext context) async {
    final t = state.t;
    if (!await confirmFog(context, t('tg_logout'), t('tg_logout_question'), yes: t('yes'), no: t('no'))) return;
    try {
      await service.logOut();
    } on TgError catch (e) {
      if (context.mounted) {
        await showFogMessage(context, t('tg_logout'), t('tg_error', {'error': e.message}), kind: MessageKind.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([state, service]),
        builder: (context, _) {
          final t = state.t;
          return Scaffold(
            appBar: AppBar(
              backgroundColor: FogColors.banner,
              foregroundColor: Colors.white,
              title: const Text('Hermes'),
              actions: [
                if (_signedIn.contains(service.state))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: TextButton.icon(
                      key: const Key('tg_logout'),
                      style: TextButton.styleFrom(foregroundColor: Colors.white),
                      icon: const Icon(Icons.logout, size: 20),
                      label: Text(t('logout_short')),
                      onPressed: () => _logOut(context),
                    ),
                  ),
              ],
            ),
            body: SafeArea(top: false, child: TelegramPage(
                    state: state, service: service, secrets: secrets, notifier: notifier, openChatId: openChatId)),
          );
        },
      );
}
