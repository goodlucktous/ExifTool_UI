import 'package:material_ui/material_ui.dart';

/// Numbers that line up in columns: every digit is as wide as the next.
const tabularFigures = [FontFeature.tabularFigures()];

/// [fontFamily] is left to the system in the app; the screenshot test names
/// the system font it has loaded, since a test has no fonts of its own.
ThemeData buildTheme(Brightness brightness, {String? fontFamily}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF2F6B8F),
    brightness: brightness,
  );
  final dark = brightness == Brightness.dark;
  final base = ThemeData(colorScheme: scheme, visualDensity: VisualDensity.compact, fontFamily: fontFamily);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? const Color(0xFF14171B) : const Color(0xFFF4F6F8),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? const Color(0xFF1C2025) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(6)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
    // Floating above the line of the log and the status bar, which it would
    // otherwise cover just when the user wants to open the log.
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      insetPadding: EdgeInsets.only(left: 16, right: 16, bottom: 64),
    ),
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    dividerTheme: DividerThemeData(space: 1, color: scheme.outlineVariant),
  );
}
