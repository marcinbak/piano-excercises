import 'package:material_ui/material_ui.dart';

/// Base 4dp spacing scale mirroring `docs/DESIGN.md`.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double touchTarget = 48;
}

/// Canonical corner radii mirroring `docs/DESIGN.md`.
abstract final class AppRadii {
  static const double button = 8;
  static const double control = 12;
  static const double card = 16;
  static const double pill = 999;
}

/// Functional motion durations; disable glows when `disableAnimations` is true.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration hitHalo = Duration(milliseconds: 260);
}

/// Font stacks mirroring `docs/DESIGN.md`.
abstract final class AppFontFamilies {
  static const String display = 'Georgia';
  static const List<String> displayFallback = <String>[
    'New York',
    'Times New Roman',
    'serif',
  ];
  static const String mono = 'Menlo';
  static const List<String> monoFallback = <String>[
    'SF Mono',
    'Roboto Mono',
    'monospace',
  ];
}

/// Semantic Midnight Conservatory color tokens mirroring `docs/DESIGN.md`.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.canvas,
    required this.surface,
    required this.elevated,
    required this.scoreSurface,
    required this.textPrimary,
    required this.textMuted,
    required this.borderSubtle,
    required this.accentPrimary,
    required this.onAccent,
    required this.success,
    required this.error,
    required this.warning,
    required this.notationInk,
    required this.notationStaffLine,
    required this.spotlightGlow,
    required this.hitHaloGlow,
    required this.playheadGlow,
  });

  static const AppSemanticColors dark = AppSemanticColors(
    canvas: Color(0xFF110E0B),
    surface: Color(0xFF231E19),
    elevated: Color(0xFF2C251E),
    scoreSurface: Color(0xFF181410),
    textPrimary: Color(0xFFF5EFE4),
    textMuted: Color(0xFFB9AFA1),
    borderSubtle: Color(0xFF7F7466),
    accentPrimary: Color(0xFFE6B566),
    onAccent: Color(0xFF17120B),
    success: Color(0xFF4ADE80),
    error: Color(0xFFF87171),
    warning: Color(0xFFFBBF24),
    notationInk: Color(0xFFF6F0E4),
    notationStaffLine: Color(0xFF8A7F70),
    spotlightGlow: Color(0x14E6B566),
    hitHaloGlow: Color(0x384ADE80),
    playheadGlow: Color(0x3DE6B566),
  );

  static const AppSemanticColors light = AppSemanticColors(
    canvas: Color(0xFFEFEAE0),
    surface: Color(0xFFFFFDFA),
    elevated: Color(0xFFF7F3EA),
    scoreSurface: Color(0xFFFFFDFA),
    textPrimary: Color(0xFF1C1814),
    textMuted: Color(0xFF59524A),
    borderSubtle: Color(0xFF8B8073),
    accentPrimary: Color(0xFF8A5A12),
    onAccent: Color(0xFFFFFFFF),
    success: Color(0xFF166534),
    error: Color(0xFFB91C1C),
    warning: Color(0xFF9A5B08),
    notationInk: Color(0xFF1A1612),
    notationStaffLine: Color(0xFF70685E),
    spotlightGlow: Color(0x128A5A12),
    hitHaloGlow: Color(0x2E166534),
    playheadGlow: Color(0x338A5A12),
  );

  final Color canvas;
  final Color surface;
  final Color elevated;
  final Color scoreSurface;
  final Color textPrimary;
  final Color textMuted;
  final Color borderSubtle;
  final Color accentPrimary;
  final Color onAccent;
  final Color success;
  final Color error;
  final Color warning;
  final Color notationInk;
  final Color notationStaffLine;
  final Color spotlightGlow;
  final Color hitHaloGlow;
  final Color playheadGlow;

  @override
  AppSemanticColors copyWith({
    Color? canvas,
    Color? surface,
    Color? elevated,
    Color? scoreSurface,
    Color? textPrimary,
    Color? textMuted,
    Color? borderSubtle,
    Color? accentPrimary,
    Color? onAccent,
    Color? success,
    Color? error,
    Color? warning,
    Color? notationInk,
    Color? notationStaffLine,
    Color? spotlightGlow,
    Color? hitHaloGlow,
    Color? playheadGlow,
  }) {
    return AppSemanticColors(
      canvas: canvas ?? this.canvas,
      surface: surface ?? this.surface,
      elevated: elevated ?? this.elevated,
      scoreSurface: scoreSurface ?? this.scoreSurface,
      textPrimary: textPrimary ?? this.textPrimary,
      textMuted: textMuted ?? this.textMuted,
      borderSubtle: borderSubtle ?? this.borderSubtle,
      accentPrimary: accentPrimary ?? this.accentPrimary,
      onAccent: onAccent ?? this.onAccent,
      success: success ?? this.success,
      error: error ?? this.error,
      warning: warning ?? this.warning,
      notationInk: notationInk ?? this.notationInk,
      notationStaffLine: notationStaffLine ?? this.notationStaffLine,
      spotlightGlow: spotlightGlow ?? this.spotlightGlow,
      hitHaloGlow: hitHaloGlow ?? this.hitHaloGlow,
      playheadGlow: playheadGlow ?? this.playheadGlow,
    );
  }

  @override
  AppSemanticColors lerp(AppSemanticColors? other, double t) {
    if (other == null) {
      return this;
    }
    return AppSemanticColors(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      elevated: Color.lerp(elevated, other.elevated, t)!,
      scoreSurface: Color.lerp(scoreSurface, other.scoreSurface, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      borderSubtle: Color.lerp(borderSubtle, other.borderSubtle, t)!,
      accentPrimary: Color.lerp(accentPrimary, other.accentPrimary, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      success: Color.lerp(success, other.success, t)!,
      error: Color.lerp(error, other.error, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      notationInk: Color.lerp(notationInk, other.notationInk, t)!,
      notationStaffLine: Color.lerp(
        notationStaffLine,
        other.notationStaffLine,
        t,
      )!,
      spotlightGlow: Color.lerp(spotlightGlow, other.spotlightGlow, t)!,
      hitHaloGlow: Color.lerp(hitHaloGlow, other.hitHaloGlow, t)!,
      playheadGlow: Color.lerp(playheadGlow, other.playheadGlow, t)!,
    );
  }
}

/// Convenience accessor for [AppSemanticColors] with brightness fallback.
extension AppSemanticColorsContext on BuildContext {
  AppSemanticColors get semanticColors {
    final theme = Theme.of(this);
    return theme.extension<AppSemanticColors>() ??
        (theme.brightness == Brightness.dark
            ? AppSemanticColors.dark
            : AppSemanticColors.light);
  }
}
