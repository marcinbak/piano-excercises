import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';

void main() {
  group('TempoModeControls', () {
    for (final viewport in const <Size>[Size(360, 640), Size(800, 360)]) {
      testWidgets(
        'renders Wait/Tempo toggle, tolerance, speed chips, and count-in with zero overflow at ${viewport.width}x${viewport.height} @ 1.6x',
        (tester) async {
          var isTempo = true;
          var tolerance = TimingTolerance.standard;
          var speed = 85;
          var restarted = 0;

          tester.view.physicalSize = viewport;
          tester.view.devicePixelRatio = 1.0;
          tester.platformDispatcher.textScaleFactorTestValue = 1.6;
          addTearDown(() {
            tester.view.reset();
            tester.platformDispatcher.clearTextScaleFactorTestValue();
          });

          await tester.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: MaterialApp(
                theme: buildMidnightConservatoryDarkTheme(),
                home: Scaffold(
                  body: StatefulBuilder(
                    builder: (_, setState) => Padding(
                      padding: const EdgeInsets.all(12),
                      child: TempoModeControls(
                        isTempoMode: isTempo,
                        tolerance: tolerance,
                        speedPercent: speed,
                        countInBeatLabel: 'Count-in 2 / 4',
                        effectiveBpm: 85,
                        onModeChanged: (v) => setState(() => isTempo = v),
                        onToleranceChanged: (t) =>
                            setState(() => tolerance = t),
                        onSpeedPercentChanged: (s) => setState(() => speed = s),
                        onRestartTempo: () => restarted += 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          expect(
            find.byKey(const ValueKey<String>('tempo_count_in_indicator')),
            findsOneWidget,
          );
          expect(find.text('Count-in 2 / 4'), findsOneWidget);

          await tester.tap(
            find.byKey(const ValueKey<String>('tempo_tolerance_strict')),
          );
          await tester.pump();
          expect(tolerance, TimingTolerance.strict);

          await tester.tap(
            find.byKey(const ValueKey<String>('tempo_speed_70')),
          );
          await tester.pump();
          expect(speed, 70);

          await tester.tap(
            find.byKey(const ValueKey<String>('tempo_restart_button')),
          );
          await tester.pump();
          expect(restarted, 1);

          await tester.tap(
            find.byKey(const ValueKey<String>('tempo_mode_wait_chip')),
          );
          await tester.pump();
          expect(isTempo, isFalse);
          expect(
            find.byKey(const ValueKey<String>('tempo_tolerance_strict')),
            findsNothing,
          );
        },
      );
    }
  });
}
