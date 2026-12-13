import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Builds the default dark Midnight Conservatory [ThemeData].
ThemeData buildMidnightConservatoryDarkTheme() {
  return _buildTheme(
    brightness: Brightness.dark,
    tokens: AppSemanticColors.dark,
  );
}

/// Builds the daylight Conservatory counterpart [ThemeData].
ThemeData buildMidnightConservatoryLightTheme() {
  return _buildTheme(
    brightness: Brightness.light,
    tokens: AppSemanticColors.light,
  );
}

ThemeData _buildTheme({
  required Brightness brightness,
  required AppSemanticColors tokens,
}) {
  final colorScheme = _buildColorScheme(brightness, tokens);
  final baseTextTheme = ThemeData(
    brightness: brightness,
    useMaterial3: true,
  ).textTheme;
  final textTheme = _buildTextTheme(baseTextTheme, tokens);
  final hairline = BorderSide(color: colorScheme.outlineVariant);

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: tokens.canvas,
    textTheme: textTheme,
    extensions: <ThemeExtension<dynamic>>[tokens],
    appBarTheme: AppBarTheme(
      backgroundColor: tokens.canvas,
      foregroundColor: tokens.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: textTheme.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: tokens.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: hairline,
      ),
    ),
    dividerTheme: DividerThemeData(
      color: colorScheme.outlineVariant,
      thickness: 1,
    ),
    navigationBarTheme: _buildNavigationBarTheme(tokens, textTheme),
    navigationRailTheme: _buildNavigationRailTheme(tokens, textTheme),
    chipTheme: _buildChipTheme(tokens, textTheme, hairline),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tokens.accentPrimary,
        foregroundColor: tokens.onAccent,
        minimumSize: const Size(0, AppSpacing.touchTarget),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tokens.textPrimary,
        minimumSize: const Size(0, AppSpacing.touchTarget),
        side: BorderSide(color: tokens.borderSubtle),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.button),
        ),
      ),
    ),
    inputDecorationTheme: _buildInputDecorationTheme(tokens),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadii.card),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tokens.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.card),
        side: hairline,
      ),
    ),
  );
}

ColorScheme _buildColorScheme(Brightness brightness, AppSemanticColors tokens) {
  final isDark = brightness == Brightness.dark;
  return ColorScheme(
    brightness: brightness,
    primary: tokens.accentPrimary,
    onPrimary: tokens.onAccent,
    primaryContainer: tokens.accentPrimary.withValues(
      alpha: isDark ? 0.2 : 0.14,
    ),
    onPrimaryContainer: tokens.textPrimary,
    secondary: tokens.accentPrimary,
    onSecondary: tokens.onAccent,
    secondaryContainer: tokens.elevated,
    onSecondaryContainer: tokens.textPrimary,
    tertiary: tokens.success,
    onTertiary: tokens.onAccent,
    error: tokens.error,
    onError: isDark ? const Color(0xFF1A0A0A) : const Color(0xFFFFFFFF),
    errorContainer: tokens.error.withValues(alpha: 0.14),
    onErrorContainer: tokens.textPrimary,
    surface: tokens.canvas,
    onSurface: tokens.textPrimary,
    surfaceContainerLowest: tokens.scoreSurface,
    surfaceContainerLow: tokens.surface,
    surfaceContainer: tokens.surface,
    surfaceContainerHigh: tokens.elevated,
    surfaceContainerHighest: tokens.elevated,
    onSurfaceVariant: tokens.textMuted,
    outline: tokens.borderSubtle,
    outlineVariant: tokens.borderSubtle.withValues(alpha: 0.32),
    shadow: const Color(0xFF000000),
    scrim: const Color(0xFF000000),
    inverseSurface: tokens.textPrimary,
    onInverseSurface: tokens.canvas,
    inversePrimary: tokens.accentPrimary,
  );
}

NavigationBarThemeData _buildNavigationBarTheme(
  AppSemanticColors tokens,
  TextTheme textTheme,
) {
  return NavigationBarThemeData(
    backgroundColor: tokens.surface,
    surfaceTintColor: Colors.transparent,
    indicatorColor: tokens.accentPrimary.withValues(alpha: 0.2),
    labelTextStyle: WidgetStateProperty.resolveWith((states) {
      final selected = states.contains(WidgetState.selected);
      return textTheme.labelMedium?.copyWith(
        color: selected ? tokens.accentPrimary : tokens.textMuted,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      );
    }),
    iconTheme: WidgetStateProperty.resolveWith((states) {
      final selected = states.contains(WidgetState.selected);
      return IconThemeData(
        color: selected ? tokens.accentPrimary : tokens.textMuted,
      );
    }),
  );
}

NavigationRailThemeData _buildNavigationRailTheme(
  AppSemanticColors tokens,
  TextTheme textTheme,
) {
  return NavigationRailThemeData(
    backgroundColor: tokens.surface,
    indicatorColor: tokens.accentPrimary.withValues(alpha: 0.2),
    selectedIconTheme: IconThemeData(color: tokens.accentPrimary),
    unselectedIconTheme: IconThemeData(color: tokens.textMuted),
    selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
      color: tokens.accentPrimary,
      fontWeight: FontWeight.w700,
    ),
    unselectedLabelTextStyle: textTheme.labelMedium?.copyWith(
      color: tokens.textMuted,
    ),
  );
}

ChipThemeData _buildChipTheme(
  AppSemanticColors tokens,
  TextTheme textTheme,
  BorderSide hairline,
) {
  return ChipThemeData(
    backgroundColor: tokens.surface,
    selectedColor: tokens.accentPrimary.withValues(alpha: 0.2),
    disabledColor: tokens.surface.withValues(alpha: 0.5),
    side: hairline,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.pill),
    ),
    labelStyle: WidgetStateTextStyle.resolveWith((states) {
      final base = textTheme.labelLarge ?? const TextStyle();
      if (states.contains(WidgetState.disabled)) {
        return base.copyWith(color: tokens.textPrimary.withValues(alpha: 0.38));
      }
      return base;
    }),
    showCheckmark: false,
  );
}

InputDecorationTheme _buildInputDecorationTheme(AppSemanticColors tokens) {
  return InputDecorationTheme(
    filled: true,
    fillColor: tokens.surface,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.md,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: tokens.borderSubtle),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: tokens.borderSubtle),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadii.control),
      borderSide: BorderSide(color: tokens.accentPrimary, width: 2),
    ),
  );
}

TextTheme _buildTextTheme(TextTheme base, AppSemanticColors tokens) {
  const tabular = <FontFeature>[FontFeature.tabularFigures()];
  return base.copyWith(
    headlineSmall: base.headlineSmall?.copyWith(
      fontFamily: AppFontFamilies.display,
      fontFamilyFallback: AppFontFamilies.displayFallback,
      fontSize: 24,
      fontWeight: FontWeight.w600,
      height: 1.2,
      letterSpacing: -0.2,
      color: tokens.textPrimary,
    ),
    titleLarge: base.titleLarge?.copyWith(
      fontFamily: AppFontFamilies.display,
      fontFamilyFallback: AppFontFamilies.displayFallback,
      fontSize: 20,
      fontWeight: FontWeight.w600,
      height: 1.25,
      letterSpacing: -0.1,
      color: tokens.textPrimary,
    ),
    titleMedium: base.titleMedium?.copyWith(
      fontFamily: AppFontFamilies.display,
      fontFamilyFallback: AppFontFamilies.displayFallback,
      fontSize: 18,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: tokens.textPrimary,
    ),
    bodyLarge: base.bodyLarge?.copyWith(
      fontSize: 15,
      height: 1.45,
      color: tokens.textPrimary,
    ),
    bodyMedium: base.bodyMedium?.copyWith(
      fontSize: 14,
      height: 1.45,
      color: tokens.textPrimary,
    ),
    bodySmall: base.bodySmall?.copyWith(
      fontSize: 12,
      height: 1.35,
      color: tokens.textMuted,
      fontFeatures: tabular,
    ),
    labelLarge: base.labelLarge?.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: tokens.textPrimary,
      fontFeatures: tabular,
    ),
    labelMedium: base.labelMedium?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: tokens.textMuted,
      fontFeatures: tabular,
    ),
    labelSmall: base.labelSmall?.copyWith(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      color: tokens.textMuted,
      fontFeatures: tabular,
    ),
  );
}
