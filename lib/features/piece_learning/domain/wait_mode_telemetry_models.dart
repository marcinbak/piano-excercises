import 'package:piano_exercises/shared/music/music.dart';

/// Pure-Dart evaluation sample passed into [WaitModeTelemetry].
final class WaitModeSample {
  WaitModeSample({
    required this.sliceOrdinal,
    required this.sliceIndex,
    required this.measureIndex,
    required this.clef,
    required Set<int> expectedMidiNotes,
    required Set<int> playedMidiNotes,
    required this.isMatch,
    required this.isWrong,
    required this.isPartial,
    required this.timestampMs,
  }) : expectedMidiNotes = Set<int>.unmodifiable(expectedMidiNotes),
       playedMidiNotes = Set<int>.unmodifiable(playedMidiNotes);

  final int sliceOrdinal;
  final int sliceIndex;
  final int measureIndex;
  final Clef clef;
  final Set<int> expectedMidiNotes;
  final Set<int> playedMidiNotes;
  final bool isMatch;
  final bool isWrong;
  final bool isPartial;
  final int timestampMs;
}

/// Aggregated error and hesitation statistics for one measure in a run.
final class MeasureTelemetryStats {
  const MeasureTelemetryStats({
    required this.measureIndex,
    required this.wrongCount,
    required this.stallCount,
    required this.totalHesitationMs,
    required this.maxHesitationMs,
  });

  final int measureIndex;
  final int wrongCount;
  final int stallCount;
  final int totalHesitationMs;
  final int maxHesitationMs;

  double get weaknessScore =>
      (wrongCount * 3.0) + (stallCount * 2.0) + (totalHesitationMs / 1500.0);
}

/// Pure-Dart mistake or stall payload emitted by [WaitModeTelemetry].
final class WaitModeMistakeLogEntry {
  WaitModeMistakeLogEntry({
    required this.measureIndex,
    required this.sliceIndex,
    required this.clef,
    required List<int> expectedMidiNotes,
    required List<int> playedMidiNotes,
    required this.hesitationMs,
    required this.occurredAtMs,
  }) : expectedMidiNotes = List<int>.unmodifiable(expectedMidiNotes),
       playedMidiNotes = List<int>.unmodifiable(playedMidiNotes);

  final int measureIndex;
  final int sliceIndex;
  final Clef clef;
  final List<int> expectedMidiNotes;
  final List<int> playedMidiNotes;
  final int hesitationMs;
  final int occurredAtMs;
}

/// Outcome returned when a single [WaitModeSample] is processed.
final class WaitModeSampleOutcome {
  const WaitModeSampleOutcome({
    required this.recordedWrong,
    required this.recordedStall,
    required this.hesitationMs,
  });

  final bool recordedWrong;
  final bool recordedStall;
  final int hesitationMs;
}

/// Summary of a completed Wait-Mode run across a stage or section.
final class WaitModeRunSummary {
  WaitModeRunSummary({
    required this.expectedSliceCount,
    required this.matchedSliceCount,
    required this.wrongNotesCount,
    required this.stallsCount,
    required this.accuracy,
    required this.errorRate,
    required this.isCleanPass,
    required Map<int, MeasureTelemetryStats> measureStats,
    required List<WaitModeMistakeLogEntry> mistakes,
  }) : measureStats = Map<int, MeasureTelemetryStats>.unmodifiable(
         measureStats,
       ),
       mistakes = List<WaitModeMistakeLogEntry>.unmodifiable(mistakes);

  final int expectedSliceCount;
  final int matchedSliceCount;
  final int wrongNotesCount;
  final int stallsCount;
  final double accuracy;
  final double errorRate;
  final bool isCleanPass;
  final Map<int, MeasureTelemetryStats> measureStats;
  final List<WaitModeMistakeLogEntry> mistakes;
}
