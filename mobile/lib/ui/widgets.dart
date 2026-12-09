// Shared widgets with the "sharp" look of the PC version.
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

// --------------------------------------------------------------------------
// Buttons
// --------------------------------------------------------------------------
/// Square button. Blue (primary) buttons get the light band of the PC version:
/// on a tap (phones have no hover), a band crosses the button from its top-left
/// to its bottom-right corner and the border lights up where it passes.
class SharpButton extends StatefulWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool danger;
  final bool expand;

  const SharpButton(this.label,
      {super.key, this.icon, this.onPressed, this.primary = false, this.danger = false, this.expand = false});

  @override
  State<SharpButton> createState() => _SharpButtonState();
}

class _SharpButtonState extends State<SharpButton> with SingleTickerProviderStateMixin {
  late final AnimationController _sweep =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _down = false;

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final Color base = !enabled
        ? FogColors.button
        : widget.primary
            ? (_down ? FogColors.accentPressed : FogColors.accent)
            : widget.danger
                ? (_down ? FogColors.error : Colors.transparent)
                : (_down ? FogColors.buttonPressed : FogColors.button);
    final Color border = widget.danger && enabled
        ? FogColors.error
        : widget.primary && enabled
            ? FogColors.accent
            : FogColors.border;
    final fg = enabled ? Colors.white : FogColors.dim;
    final content = Row(
      mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.icon != null) ...[
          Icon(widget.icon, size: 18, color: fg),
          if (widget.label.isNotEmpty) const SizedBox(width: 8),
        ],
        if (widget.label.isNotEmpty)
          Flexible(
          child: Text(widget.label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: fg, fontWeight: widget.primary ? FontWeight.w600 : FontWeight.w500, fontSize: 15)),
        ),
      ],
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled
            ? (_) {
                setState(() => _down = true);
                if (widget.primary) _sweep.forward(from: 0);
              }
            : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                widget.onPressed!();
              }
            : null,
        child: AnimatedBuilder(
          animation: _sweep,
          builder: (context, child) => CustomPaint(
            painter: _ButtonPainter(
              base: base,
              border: border,
              progress: widget.primary && enabled && _sweep.isAnimating ? _sweep.value : null,
            ),
            child: child,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 46),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Center(widthFactor: widget.expand ? null : 1, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

class _ButtonPainter extends CustomPainter {
  final Color base;
  final Color border;
  final double? progress; // null: no band
  _ButtonPainter({required this.base, required this.border, this.progress});

  static const band = 0.10, fade = 0.025;

  /// Diagonal gradient: `inside` in the band centred on `centre`, `outside` elsewhere.
  Shader _band(Rect r, double centre, Color inside, Color outside) {
    final lo = centre - band, hi = centre + band;
    final stops = <double>[0, lo, lo + fade, hi - fade, hi, 1]
        .map((s) => s.clamp(0.0, 1.0))
        .toList();
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [outside, outside, inside, inside, outside, outside],
      stops: stops,
    ).createShader(r);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final p = progress;
    if (p == null) {
      canvas.drawRect(r, Paint()..color = base);
      canvas.drawRect(r.deflate(0.5), Paint()
        ..style = PaintingStyle.stroke
        ..color = border);
      return;
    }
    final centre = -band + p * (1 + 2 * band);
    canvas.drawRect(r, Paint()..shader = _band(r, centre, FogColors.accentLight, base));
    canvas.drawRect(
        r.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..shader = _band(r, centre, Colors.white, border));
  }

  @override
  bool shouldRepaint(_ButtonPainter old) =>
      old.progress != progress || old.base != base || old.border != border;
}

// --------------------------------------------------------------------------
// Fields
// --------------------------------------------------------------------------
/// "[" on the left and "]" on the right, wrapping around the corners: solid
/// white sides, returns that fade out along the top and bottom edges.
class _BracketPainter extends CustomPainter {
  final double opacity;
  _BracketPainter(this.opacity);

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final w = size.width, h = size.height;
    final white = Colors.white.withValues(alpha: 0.92 * opacity);
    final side = Paint()
      ..color = white
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0.5, 0), Offset(0.5, h), side);
    canvas.drawLine(Offset(w - 0.5, 0), Offset(w - 0.5, h), side);
    const reach = 0.14;
    final across = Paint()
      ..strokeWidth = 1
      ..shader = LinearGradient(colors: [
        white,
        white.withValues(alpha: 0),
        white.withValues(alpha: 0),
        white,
      ], stops: const [0, reach, 1 - reach, 1])
          .createShader(Offset.zero & size);
    canvas.drawLine(const Offset(0, 0.5), Offset(w, 0.5), across);
    canvas.drawLine(Offset(0, h - 0.5), Offset(w, h - 0.5), across);
  }

  @override
  bool shouldRepaint(_BracketPainter old) => old.opacity != opacity;
}

/// Dark field with brackets [ ] while it is active (focused).
class Brackets extends StatelessWidget {
  final bool active;
  final Widget child;
  const Brackets({super.key, required this.active, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: active ? 1 : 0),
        duration: const Duration(milliseconds: 160),
        builder: (context, v, child) =>
            CustomPaint(foregroundPainter: _BracketPainter(v), child: child),
        child: child,
      );
}

/// Text field; `secret` hides the text (filled circles) and adds the eye button.
class FogField extends StatefulWidget {
  final TextEditingController controller;
  final String? hint;
  final bool secret;
  final String? showLabel, hideLabel;
  final TextInputAction action;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;
  final bool multiline;

  const FogField({
    super.key,
    required this.controller,
    this.hint,
    this.secret = false,
    this.showLabel,
    this.hideLabel,
    this.action = TextInputAction.next,
    this.keyboard,
    this.onChanged,
    this.multiline = false,
  });

  @override
  State<FogField> createState() => _FogFieldState();
}

class _FogFieldState extends State<FogField> {
  final _focus = FocusNode();
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Brackets(
      active: _focus.hasFocus,
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        obscureText: widget.secret && _hidden,
        obscuringCharacter: '•', // solid round dot, present in every font
        enableSuggestions: !widget.secret,
        autocorrect: !widget.secret,
        textInputAction: widget.action,
        keyboardType: widget.multiline ? TextInputType.multiline : widget.keyboard,
        minLines: 1,
        maxLines: widget.multiline ? 5 : 1,
        onChanged: widget.onChanged,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: const TextStyle(color: Color(0x73FFFFFF)),
          filled: true,
          fillColor: FogColors.field,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          border: InputBorder.none,
          suffixIcon: widget.secret
              ? IconButton(
                  tooltip: _hidden ? widget.showLabel : widget.hideLabel,
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      color: Colors.white, size: 20),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : null,
        ),
      ),
    );
  }
}

/// Dark box (read-only information), like a field.
class InfoBox extends StatelessWidget {
  final Widget child;
  final Widget? trailing;
  const InfoBox({super.key, required this.child, this.trailing});

  @override
  Widget build(BuildContext context) => Container(
        color: FogColors.field,
        constraints: const BoxConstraints(minHeight: 46),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Expanded(child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 14), child: child)),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      );
}

class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 14),
        child: Text(text, style: const TextStyle(fontSize: 14, color: Colors.white)),
      );
}

/// Label, switch and its Yes / No state.
class SwitchRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String yes, no;
  final String? info;

  const SwitchRow(
      {super.key,
      required this.label,
      required this.value,
      required this.onChanged,
      required this.yes,
      required this.no,
      this.info});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              onTap: info == null ? null : () => showFogMessage(context, label, info!),
              child: Row(children: [
                Flexible(child: Text(label, style: const TextStyle(fontSize: 14))),
                if (info != null)
                  const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: Icon(Icons.info_outline, size: 16, color: FogColors.dim),
                  ),
              ]),
            ),
          ),
          Switch(value: value, onChanged: onChanged),
          SizedBox(width: 34, child: Text(value ? yes : no, style: const TextStyle(fontSize: 14))),
        ]),
      );
}

// --------------------------------------------------------------------------
// Alerts
// --------------------------------------------------------------------------
enum MessageKind { info, warning, error }

Future<void> showFogMessage(BuildContext context, String title, String text,
    {MessageKind kind = MessageKind.info, String ok = 'OK', bool selectable = false}) {
  final color = switch (kind) {
    MessageKind.info => FogColors.accent,
    MessageKind.warning => FogColors.warning,
    MessageKind.error => FogColors.error,
  };
  final icon = switch (kind) {
    MessageKind.info => Icons.info,
    MessageKind.warning => Icons.warning_rounded,
    MessageKind.error => Icons.error,
  };
  return showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(icon, color: color, size: 34),
      title: Text(title),
      content: SingleChildScrollView(child: selectable ? SelectableText(text) : Text(text)),
      actions: [SharpButton(ok, primary: true, onPressed: () => Navigator.pop(ctx))],
    ),
  );
}

Future<bool> confirmFog(BuildContext context, String title, String text,
    {required String yes, required String no}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.help, color: FogColors.accent, size: 34),
      title: Text(title),
      content: Text(text),
      actions: [
        SharpButton(no, onPressed: () => Navigator.pop(ctx, false)),
        SharpButton(yes, primary: true, onPressed: () => Navigator.pop(ctx, true)),
      ],
    ),
  );
  return r ?? false;
}
