// Colours and theme: the dark, "sharp" look of the PC version (square corners,
// white text, blue accent).
import 'package:material_ui/material_ui.dart';

class FogColors {
  static const background = Color(0xFF19191A);
  static const banner = Color(0xFF0F0F10);
  static const panel = Color(0xFF1F1F21);
  static const field = Color(0xFF111112);
  static const button = Color(0xFF2A2A2F);
  static const buttonPressed = Color(0xFF35353B);
  static const border = Color(0xFF2E2E33);
  static const accent = Color(0xFF5B7CFA);
  static const accentPressed = Color(0xFF4A68DC);
  static const accentLight = Color(0xFF8399FB); // accent + 25 % white (sweep band)
  static const warning = Color(0xFFD9A441);
  static const error = Color(0xFFE05555);
  static const success = Color(0xFF4CC38A);
  static const text = Colors.white;
  static const dim = Color(0x96FFFFFF);
}

ThemeData fogTheme() {
  const square = RoundedRectangleBorder(borderRadius: BorderRadius.zero);
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
      primary: FogColors.accent,
      onPrimary: Colors.white,
      surface: FogColors.panel,
      onSurface: Colors.white,
      error: FogColors.error,
    ),
  );
  return base.copyWith(
    scaffoldBackgroundColor: FogColors.background,
    textTheme: base.textTheme.apply(bodyColor: Colors.white, displayColor: Colors.white),
    dialogTheme: const DialogThemeData(
      backgroundColor: FogColors.background,
      shape: square,
      titleTextStyle: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600),
      contentTextStyle: TextStyle(color: Colors.white, fontSize: 15, height: 1.35),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: FogColors.banner,
      shape: square,
      showDragHandle: true,
      dragHandleColor: FogColors.dim,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: FogColors.panel,
      contentTextStyle: TextStyle(color: Colors.white),
      shape: square,
      behavior: SnackBarBehavior.floating,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? FogColors.accent : const Color(0xFF3A3A41)),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: FogColors.accent,
      linearTrackColor: FogColors.field,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: Colors.white,
      selectionColor: FogColors.accent,
      selectionHandleColor: FogColors.accent,
    ),
    iconTheme: const IconThemeData(color: Colors.white),
    dividerColor: FogColors.border,
  );
}
