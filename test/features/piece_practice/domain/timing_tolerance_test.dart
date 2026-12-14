import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';

void main() {
  group('TimingTolerance', () {
    test('defines exact on-time and off-beat windows for all presets', () {
      expect(TimingTolerance.relaxed.onTimeWindowMs, 180);
      expect(TimingTolerance.relaxed.offBeatWindowMs, 320);

      expect(TimingTolerance.standard.onTimeWindowMs, 110);
      expect(TimingTolerance.standard.offBeatWindowMs, 200);

      expect(TimingTolerance.strict.onTimeWindowMs, 60);
      expect(TimingTolerance.strict.offBeatWindowMs, 120);
    });

    test('grades signed onset offsets accurately at boundaries', () {
      expect(TimingTolerance.relaxed.gradeOffsetMs(0), TimingHitGrade.onTime);
      expect(TimingTolerance.relaxed.gradeOffsetMs(180), TimingHitGrade.onTime);
      expect(
        TimingTolerance.relaxed.gradeOffsetMs(-180),
        TimingHitGrade.onTime,
      );
      expect(
        TimingTolerance.relaxed.gradeOffsetMs(181),
        TimingHitGrade.offBeat,
      );
      expect(
        TimingTolerance.relaxed.gradeOffsetMs(-320),
        TimingHitGrade.offBeat,
      );
      expect(TimingTolerance.relaxed.gradeOffsetMs(321), TimingHitGrade.missed);

      expect(
        TimingTolerance.standard.gradeOffsetMs(110),
        TimingHitGrade.onTime,
      );
      expect(
        TimingTolerance.standard.gradeOffsetMs(-111),
        TimingHitGrade.offBeat,
      );
      expect(
        TimingTolerance.standard.gradeOffsetMs(200),
        TimingHitGrade.offBeat,
      );
      expect(
        TimingTolerance.standard.gradeOffsetMs(-201),
        TimingHitGrade.missed,
      );

      expect(TimingTolerance.strict.gradeOffsetMs(60), TimingHitGrade.onTime);
      expect(TimingTolerance.strict.gradeOffsetMs(-61), TimingHitGrade.offBeat);
      expect(TimingTolerance.strict.gradeOffsetMs(120), TimingHitGrade.offBeat);
      expect(TimingTolerance.strict.gradeOffsetMs(-121), TimingHitGrade.missed);
    });

    test('maps catalog difficulty tiers 1..5 to default tolerances', () {
      expect(
        TimingTolerance.defaultForDifficultyTier(1),
        TimingTolerance.relaxed,
      );
      expect(
        TimingTolerance.defaultForDifficultyTier(2),
        TimingTolerance.relaxed,
      );
      expect(
        TimingTolerance.defaultForDifficultyTier(3),
        TimingTolerance.standard,
      );
      expect(
        TimingTolerance.defaultForDifficultyTier(4),
        TimingTolerance.strict,
      );
      expect(
        TimingTolerance.defaultForDifficultyTier(5),
        TimingTolerance.strict,
      );
    });
  });
}
