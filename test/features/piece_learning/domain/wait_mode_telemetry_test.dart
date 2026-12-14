import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';
import 'package:piano_exercises/shared/music/music.dart';

WaitModeSample _sample({
  required int ordinal,
  required int measureIndex,
  required int timestampMs,
  Clef clef = Clef.treble,
  bool isMatch = true,
  bool isWrong = false,
  bool isPartial = false,
}) {
  return WaitModeSample(
    sliceOrdinal: ordinal,
    sliceIndex: ordinal,
    measureIndex: measureIndex,
    clef: clef,
    expectedMidiNotes: const <int>{60},
    playedMidiNotes: isWrong ? const <int>{61} : const <int>{60},
    isMatch: isMatch,
    isWrong: isWrong,
    isPartial: isPartial,
    timestampMs: timestampMs,
  );
}

void main() {
  group('WaitModeTelemetry', () {
    test('records pitch errors and hesitation stalls (>1500ms) while ignoring partial chords', () {
      final telemetry = WaitModeTelemetry();
      telemetry.startRun(
        expectedSliceCount: 10,
        nowMs: 0,
        initialSliceOrdinal: 0,
      );

      // Slice 0: partial chord at 200ms then clean match at 400ms (not a stall).
      final partial = telemetry.recordSample(
        _sample(
          ordinal: 0,
          measureIndex: 0,
          timestampMs: 200,
          isMatch: false,
          isPartial: true,
        ),
      );
      expect(partial.recordedWrong, isFalse);
      expect(partial.recordedStall, isFalse);

      final match0 = telemetry.recordSample(
        _sample(ordinal: 0, measureIndex: 0, timestampMs: 400),
      );
      expect(match0.recordedStall, isFalse);

      // Slice 1: 1600ms hesitation (>1500ms) -> 1 stall logged.
      telemetry.onSliceActivated(1, nowMs: 400);
      final match1 = telemetry.recordSample(
        _sample(ordinal: 1, measureIndex: 1, timestampMs: 2001),
      );
      expect(match1.recordedStall, isTrue);

      // Slice 2: wrong note then match.
      telemetry.onSliceActivated(2, nowMs: 2001);
      final wrong2 = telemetry.recordSample(
        _sample(
          ordinal: 2,
          measureIndex: 2,
          timestampMs: 2300,
          isMatch: false,
          isWrong: true,
        ),
      );
      expect(wrong2.recordedWrong, isTrue);
      telemetry.recordSample(
        _sample(ordinal: 2, measureIndex: 2, timestampMs: 2500),
      );

      for (var i = 3; i < 10; i += 1) {
        telemetry.onSliceActivated(i, nowMs: 2500 + i * 100);
        telemetry.recordSample(
          _sample(ordinal: i, measureIndex: 3, timestampMs: 2550 + i * 100),
        );
      }

      final summary = telemetry.summarize();
      expect(summary.matchedSliceCount, 10);
      expect(summary.wrongNotesCount, 1);
      expect(summary.stallsCount, 1);
      expect(summary.accuracy, closeTo(10 / 11, 0.001));
      expect(summary.isCleanPass, isTrue); // 90.9% >= 90%, 1 <= 1 stall
      expect(summary.mistakes, hasLength(2));
      expect(summary.measureStats[1]?.stallCount, 1);
      expect(summary.measureStats[2]?.wrongCount, 1);
    });

    test('excludes paused duration so mid-run disconnects never create false stalls', () {
      final telemetry = WaitModeTelemetry();
      telemetry.startRun(
        expectedSliceCount: 2,
        nowMs: 100,
        initialSliceOrdinal: 0,
      );

      // Active 500ms -> paused 10,000ms -> active 400ms => 900ms active (no stall).
      telemetry.setPaused(true, nowMs: 600);
      telemetry.setPaused(false, nowMs: 10600);
      final outcome = telemetry.recordSample(
        _sample(ordinal: 0, measureIndex: 0, timestampMs: 11000),
      );
      expect(outcome.hesitationMs, 900);
      expect(outcome.recordedStall, isFalse);

      telemetry.onSliceActivated(1, nowMs: 11000);
      telemetry.recordSample(
        _sample(ordinal: 1, measureIndex: 0, timestampMs: 11300),
      );

      final summary = telemetry.summarize();
      expect(summary.stallsCount, 0);
      expect(summary.isCleanPass, isTrue);
    });

    test('rejects clean pass when fewer than expected slices were matched', () {
      final telemetry = WaitModeTelemetry();
      telemetry.startRun(
        expectedSliceCount: 8,
        nowMs: 0,
        initialSliceOrdinal: 6,
      );
      telemetry.recordSample(
        _sample(ordinal: 6, measureIndex: 3, timestampMs: 100),
      );
      telemetry.recordSample(
        _sample(ordinal: 7, measureIndex: 3, timestampMs: 200),
      );

      final summary = telemetry.summarize();
      expect(summary.matchedSliceCount, 2);
      expect(summary.accuracy, closeTo(0.25, 0.001));
      expect(summary.isCleanPass, isFalse);
    });

    test('caps logged mistakes per run at maxMistakesPerRun while keeping accuracy count', () {
      final telemetry = WaitModeTelemetry();
      telemetry.startRun(
        expectedSliceCount: 1,
        nowMs: 0,
        initialSliceOrdinal: 0,
      );
      for (var i = 0; i < 250; i += 1) {
        telemetry.recordSample(
          _sample(
            ordinal: 0,
            measureIndex: 0,
            timestampMs: 100 + i * 10,
            isMatch: false,
            isWrong: true,
          ),
        );
      }

      final summary = telemetry.summarize();
      expect(summary.wrongNotesCount, 250);
      expect(
        summary.mistakes,
        hasLength(WaitModeTelemetry.defaultMaxMistakesPerRun),
      );
    });
  });
}
