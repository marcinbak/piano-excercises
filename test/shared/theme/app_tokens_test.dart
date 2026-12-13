import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

double _relativeLuminance(Color color) {
  double linearize(double channel) {
    return channel <= 0.03928
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linearize(color.r) +
      0.7152 * linearize(color.g) +
      0.0722 * linearize(color.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('AppSemanticColors WCAG contrast', () {
    for (final entry in <String, AppSemanticColors>{
      'dark': AppSemanticColors.dark,
      'light': AppSemanticColors.light,
    }.entries) {
      test('${entry.key} tokens meet docs/DESIGN.md contrast minimums', () {
        final t = entry.value;
        expect(_contrastRatio(t.surface, t.canvas), greaterThanOrEqualTo(1.15));
        expect(
          _contrastRatio(t.textPrimary, t.surface),
          greaterThanOrEqualTo(7.0),
        );
        expect(
          _contrastRatio(t.textMuted, t.surface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          _contrastRatio(t.borderSubtle, t.surface),
          greaterThanOrEqualTo(3.0),
        );
        expect(
          _contrastRatio(t.accentPrimary, t.onAccent),
          greaterThanOrEqualTo(4.5),
        );
        expect(_contrastRatio(t.success, t.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(t.error, t.surface), greaterThanOrEqualTo(4.5));
        expect(_contrastRatio(t.warning, t.surface), greaterThanOrEqualTo(4.5));
        expect(
          _contrastRatio(t.notationInk, t.scoreSurface),
          greaterThanOrEqualTo(12.0),
        );
        expect(
          _contrastRatio(t.notationStaffLine, t.scoreSurface),
          greaterThanOrEqualTo(3.0),
        );
      });
    }
  });

  group('Midnight Conservatory ThemeData', () {
    test('dark and light themes register AppSemanticColors extension', () {
      final dark = buildMidnightConservatoryDarkTheme();
      final light = buildMidnightConservatoryLightTheme();

      expect(dark.brightness, Brightness.dark);
      expect(dark.extension<AppSemanticColors>(), AppSemanticColors.dark);
      expect(light.brightness, Brightness.light);
      expect(light.extension<AppSemanticColors>(), AppSemanticColors.light);
    });
  });
}
