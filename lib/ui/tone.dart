import 'package:material_ui/material_ui.dart';

/// The one accent: what is playing, what is selected and text buttons.
const blue = Color(0xFF62B6FF);

/// Everything else is black, grey or white, so covers bring the colour.
const pocketColors = ColorScheme(
  brightness: Brightness.dark,
  surface: Color(0xFF000000),
  surfaceContainer: Color(0xFF17171A),
  surfaceContainerHigh: Color(0xFF242428),
  surfaceContainerHighest: Color(0xFF3A3A40),
  onSurface: Color(0xFFFFFFFF),
  onSurfaceVariant: Color(0xFFB6B6BD),
  primary: blue,
  onPrimary: Color(0xFF000000),
  secondary: blue,
  onSecondary: Color(0xFF000000),
  outline: Color(0xFF7D7D86),
  outlineVariant: Color(0xFF3A3A40),
  error: Color(0xFFFF8A73),
  onError: Color(0xFF000000),
);

ThemeData pocketTheme() {
  const c = pocketColors;
  final theme = ThemeData(colorScheme: c, fontFamily: 'Gabarito', splashFactory: InkSparkle.splashFactory);
  TextStyle type(double size, double weight, double height, [Color? color]) => TextStyle(
        fontFamily: 'Gabarito',
        fontSize: size,
        height: height,
        letterSpacing: 0,
        color: color ?? c.onSurface,
        fontVariations: [FontVariation('wght', weight)],
      );
  return theme.copyWith(
    scaffoldBackgroundColor: c.surface,
    textTheme: theme.textTheme.copyWith(
      displaySmall: type(36, 640, 1.05),
      headlineSmall: type(26, 620, 1.12),
      titleLarge: type(21, 600, 1.2),
      titleMedium: type(17, 520, 1.25),
      bodyLarge: type(17, 440, 1.35),
      bodyMedium: type(15, 420, 1.35, c.onSurfaceVariant),
      labelLarge: type(17, 600, 1.2),
      bodySmall: type(13.5, 460, 1.3, c.onSurfaceVariant),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surfaceContainer,
      showDragHandle: true,
      dragHandleColor: c.outline,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.surfaceContainer),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.onSurface,
      contentTextStyle: type(15.5, 520, 1.3, c.surface),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surfaceContainer,
      hintStyle: type(17, 420, 1.3, c.onSurfaceVariant),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide.none),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: c.primary, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.onSurface,
        foregroundColor: c.surface,
        minimumSize: const Size(0, 54),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        textStyle: type(17, 600, 1.2),
        shape: const StadiumBorder(),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), textStyle: type(16, 580, 1.2)),
    ),
  );
}
