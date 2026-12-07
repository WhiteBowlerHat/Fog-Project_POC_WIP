// Main screen: logo, Settings / Help, tagline, [Encrypt | Decrypt], then the
// chosen panel (both keep their contents when switching).
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_state.dart';
import 'decrypt_page.dart';
import 'encrypt_page.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart';

const repoUrl = 'https://github.com/WhiteBowlerHat/Fog-Project_POC_WIP';
const version = 'Version M_0.0.1'; // M = mobile (the PC version is C_x.y.z)

class Home extends StatefulWidget {
  final AppState state;
  const Home({super.key, required this.state});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int _panel = 0; // 0 encrypt, 1 decrypt

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final t = widget.state.t;
        return Scaffold(
          body: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 6, 0),
                child: Row(children: [
                  Image.asset('assets/logo.png',
                      height: 40, color: Colors.white, colorBlendMode: BlendMode.srcIn, semanticLabel: 'Fog'),
                  const Spacer(),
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
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 12),
                child: Text(t('tagline'),
                    style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xBEFFFFFF), fontSize: 14)),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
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
              Icon(icon, size: 18, color: Colors.white),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            ]),
          ),
        ),
      );
}

class _Option extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Option({required this.label, required this.selected, required this.onTap});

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
