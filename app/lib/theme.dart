import 'package:material_ui/material_ui.dart';

/// The colors of a match under floodlights. The app is always dark.
abstract final class AppColors {
  static const night = Color(0xFF06140E); // bars and panels
  static const turf = Color(0xFF0C2B1E); // page background
  static const turfLight = Color(0xFF123A29); // chips, hovered rows
  static const grass = Color(0xFF1D6B43); // stripes of a drawn pitch
  static const grassDark = Color(0xFF1A6140);
  static const line = Color(0xFF2B5443);
  static const ink = Color(0xFFF4FBF4);
  static const inkSoft = Color(0xFFA9C4B5);
  static const bib = Color(0xFFFF6A2B); // the orange of training bibs: main actions, you, last places
  static const onBib = Color(0xFF1D0A02);
}

/// Narrower screens get the phone layout, with tabs at the bottom.
bool isPhone(BuildContext context) => MediaQuery.sizeOf(context).width < 760;

/// Scoreboard letters, for headings, times and numbers.
TextStyle display(double size, {Color color = AppColors.ink}) => TextStyle(
      fontFamily: 'SairaExtraCondensed',
      fontFamilyFallback: const ['Barlow'], // has the ₺ sign
      fontWeight: FontWeight.w800,
      fontSize: size,
      height: 0.97,
      letterSpacing: size * -0.01,
      color: color,
    );

ThemeData buildTheme() {
  const scheme = ColorScheme.dark(
    primary: AppColors.bib,
    onPrimary: AppColors.onBib,
    secondary: AppColors.ink,
    onSecondary: AppColors.night,
    surface: AppColors.turf,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.inkSoft,
    surfaceContainerHighest: AppColors.turfLight,
    outline: Color(0xFF6F9A85),
    outlineVariant: AppColors.line,
    error: Color(0xFFFFB4A9),
    onError: Color(0xFF3A0703),
  );
  final base = ThemeData(colorScheme: scheme, fontFamily: 'Barlow', scaffoldBackgroundColor: AppColors.turf);
  TextStyle body(double size, [FontWeight weight = FontWeight.w400]) => TextStyle(
      fontFamily: 'Barlow', fontSize: size, fontWeight: weight, height: 1.45, letterSpacing: 0, color: AppColors.ink);
  const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(6)));
  const buttonSize = Size(64, 52);
  const buttonPadding = EdgeInsets.symmetric(horizontal: 24);
  const buttonText = TextStyle(fontFamily: 'Barlow', fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: 0);

  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineMedium: display(56),
      headlineSmall: display(40),
      titleLarge: display(34),
      titleMedium: body(17, FontWeight.w500),
      bodyLarge: body(17),
      bodyMedium: body(17),
      bodySmall: body(15),
      labelLarge: body(17, FontWeight.w600),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.line, space: 1, thickness: 1),
    focusColor: AppColors.bib.withValues(alpha: 0.35),
    hoverColor: AppColors.turfLight.withValues(alpha: 0.7),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: AppColors.night,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          minimumSize: buttonSize, padding: buttonPadding, shape: shape, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: buttonSize,
        padding: buttonPadding,
        shape: shape,
        textStyle: buttonText,
        foregroundColor: AppColors.ink,
        side: const BorderSide(color: Color(0xAAF4FBF4), width: 2),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.ink,
        minimumSize: const Size(48, 48),
        shape: shape,
        textStyle: buttonText.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: const OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(6))),
      filled: true,
      fillColor: AppColors.turf,
      hintStyle: body(17).copyWith(color: AppColors.inkSoft),
      helperMaxLines: 3,
      errorMaxLines: 3,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: AppColors.turfLight,
      shape: shape,
      labelTextStyle: WidgetStatePropertyAll(body(17, FontWeight.w500)),
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: AppColors.night,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(8))),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      width: 420,
      backgroundColor: AppColors.ink,
      contentTextStyle: body(17, FontWeight.w500).copyWith(color: AppColors.night),
    ),
  );
}
