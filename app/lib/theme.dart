import 'package:material_ui/material_ui.dart';

/// Colors with a fixed meaning. Everything else comes from the theme's color scheme.
abstract final class AppColors {
  static const pitch = Color(0xFF0F4C36); // deep turf green: brand, main actions
  static const turf = Color(0xFF2E8B57); // filled player spots
  static const floodlight = Color(0xFFFFC83D); // almost full, your own matches
  static const chalk = Color(0xFFF4F7F3); // page background
  static const line = Color(0xFFD5DED5); // borders, empty spots
  static const ink = Color(0xFF14231C);
  static const inkSoft = Color(0xFF4D5F55);
}

const condensed = 'RobotoCondensed';

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.pitch,
    primary: AppColors.pitch,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkSoft,
    outlineVariant: AppColors.line,
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Roboto', scaffoldBackgroundColor: AppColors.chalk);
  TextStyle? head(TextStyle? s) => s?.copyWith(fontFamily: condensed, fontWeight: FontWeight.w700, height: 1.1);
  const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8)));
  const buttonSize = Size(64, 48);

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: head(base.textTheme.headlineMedium),
      headlineSmall: head(base.textTheme.headlineSmall),
      titleLarge: head(base.textTheme.titleLarge),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: Colors.white,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(12)),
        side: BorderSide(color: AppColors.line),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: buttonSize, shape: shape)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: buttonSize, shape: shape)),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
      filled: true,
      fillColor: Colors.white,
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    dialogTheme: const DialogThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, width: 420),
  );
}
