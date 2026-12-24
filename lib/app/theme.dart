import 'package:material_ui/material_ui.dart';

import 'colors.dart';

/// Baloo 2 is a variable font, so its weight is set through the `wght` axis
/// as well as [FontWeight].
TextStyle baloo(double size, int weight, {Color color = AppColors.ink}) {
  return TextStyle(
    fontFamily: 'Baloo 2',
    fontSize: size,
    fontWeight: FontWeight.values[(weight ~/ 100) - 1],
    fontVariations: [FontVariation('wght', weight.toDouble())],
    color: color,
    height: 1.2,
  );
}

TextStyle mukta(double size, FontWeight weight, {Color color = AppColors.ink}) {
  return TextStyle(
    fontFamily: 'Mukta',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: 1.35,
  );
}

/// Light only. Dark mode is not designed yet.
ThemeData buildAppTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: AppColors.ink,
    onPrimary: AppColors.card,
    secondary: AppColors.marigold,
    onSecondary: AppColors.ink,
    tertiary: AppColors.shared,
    onTertiary: AppColors.ink,
    error: AppColors.rust,
    onError: AppColors.card,
    surface: AppColors.card,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.mutedText,
    outline: AppColors.line,
    outlineVariant: AppColors.line,
  );

  final textTheme = TextTheme(
    // Large amounts.
    displayLarge: baloo(76, 800),
    displayMedium: baloo(48, 800),
    displaySmall: baloo(36, 800),
    // Headings.
    headlineLarge: baloo(32, 800),
    headlineMedium: baloo(28, 700),
    headlineSmall: baloo(24, 700),
    titleLarge: baloo(20, 700),
    titleMedium: mukta(18, FontWeight.w700),
    titleSmall: mukta(16, FontWeight.w600),
    // Body. Nothing below 14.
    bodyLarge: mukta(16, FontWeight.w400),
    bodyMedium: mukta(16, FontWeight.w400),
    bodySmall: mukta(14, FontWeight.w400, color: AppColors.mutedText),
    labelLarge: mukta(16, FontWeight.w600),
    labelMedium: mukta(14, FontWeight.w600),
    labelSmall: mukta(14, FontWeight.w500),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.ground,
    fontFamily: 'Mukta',
    textTheme: textTheme,
    dividerTheme: const DividerThemeData(
      color: AppColors.line,
      thickness: 1,
      space: 1,
    ),
    // No shadows anywhere; things are separated by colour.
    shadowColor: Colors.transparent,
    appBarTheme: const AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: AppColors.ground,
      foregroundColor: AppColors.ink,
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: AppColors.card,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(20)),
      ),
    ),
    splashFactory: InkRipple.splashFactory,
  );
}
