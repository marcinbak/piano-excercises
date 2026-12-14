import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Playable score slice target scheduled on the Tempo-Mode millisecond timeline.
final class TempoSliceTarget {
  TempoSliceTarget({
    required this.targetIndex,
    required this.sliceOrdinal,
    required this.sliceIndex,
    required this.measureIndex,
    required this.measureNumber,
    required this.expectedOnsetMs,
    required this.sliceEndMs,
    required Set<MidiNote> requiredPitches,
    required Set<MidiNote> sustainedPitches,
    required this.clef,
    required this.activeKeySignature,
  }) : requiredPitches = Set<MidiNote>.unmodifiable(requiredPitches),
       sustainedPitches = Set<MidiNote>.unmodifiable(sustainedPitches);

  final int targetIndex;
  final int sliceOrdinal;
  final int sliceIndex;
  final int measureIndex;
  final int measureNumber;
  final int expectedOnsetMs;
  final int sliceEndMs;
  final Set<MidiNote> requiredPitches;
  final Set<MidiNote> sustainedPitches;
  final Clef clef;
  final KeySignature activeKeySignature;

  Set<MidiNote> get allowedPitches => requiredPitches.union(sustainedPitches);
}

/// Chronological slice window for the rolling playhead cursor.
final class TempoTimelineSlice {
  const TempoTimelineSlice({
    required this.sliceOrdinal,
    required this.sliceIndex,
    required this.measureNumber,
    required this.startMs,
    required this.endMs,
  });

  final int sliceOrdinal;
  final int sliceIndex;
  final int measureNumber;
  final int startMs;
  final int endMs;
}

/// Per-slice grading event emitted when a target is hit or missed.
final class TempoEvaluationEvent {
  TempoEvaluationEvent({
    required this.targetIndex,
    required this.sliceOrdinal,
    required this.sliceIndex,
    required this.measureIndex,
    required this.measureNumber,
    required this.grade,
    required this.timingOffsetMs,
    required this.clef,
    required Set<MidiNote> expectedPitches,
    required Set<MidiNote> playedPitches,
    required Set<MidiNote> wrongPitches,
    required Set<MidiNote> missingPitches,
    required List<StaffNote> wrongStaffNotes,
    required this.timestampMs,
  }) : expectedPitches = Set<MidiNote>.unmodifiable(expectedPitches),
       playedPitches = Set<MidiNote>.unmodifiable(playedPitches),
       wrongPitches = Set<MidiNote>.unmodifiable(wrongPitches),
       missingPitches = Set<MidiNote>.unmodifiable(missingPitches),
       wrongStaffNotes = List<StaffNote>.unmodifiable(wrongStaffNotes);

  final int targetIndex;
  final int sliceOrdinal;
  final int sliceIndex;
  final int measureIndex;
  final int measureNumber;
  final TimingHitGrade grade;
  final int? timingOffsetMs;
  final Clef clef;
  final Set<MidiNote> expectedPitches;
  final Set<MidiNote> playedPitches;
  final Set<MidiNote> wrongPitches;
  final Set<MidiNote> missingPitches;
  final List<StaffNote> wrongStaffNotes;
  final int timestampMs;
}

/// Output produced by handling one MIDI chord flush inside `TempoModeEvaluator`.
final class TempoChordOutcome {
  TempoChordOutcome({
    List<TempoEvaluationEvent> events = const <TempoEvaluationEvent>[],
    List<StaffNote> wrongStaffNotes = const <StaffNote>[],
    this.wrongSliceIndex,
  }) : events = List<TempoEvaluationEvent>.unmodifiable(events),
       wrongStaffNotes = List<StaffNote>.unmodifiable(wrongStaffNotes);

  final List<TempoEvaluationEvent> events;
  final List<StaffNote> wrongStaffNotes;
  final int? wrongSliceIndex;
}

/// Aggregated timing and pitch stats for one measure in a Tempo-Mode run.
final class TempoMeasureStats {
  const TempoMeasureStats({
    required this.measureIndex,
    required this.onTimeCount,
    required this.offBeatCount,
    required this.missedCount,
    required this.wrongCount,
  });

  final int measureIndex;
  final int onTimeCount;
  final int offBeatCount;
  final int missedCount;
  final int wrongCount;

  double get weaknessScore =>
      (wrongCount * 2.0) + (missedCount * 2.0) + (offBeatCount * 0.75);
}

/// Structured mistake or timing drift entry ready for telemetry persistence.
final class TempoMistakeEntry {
  TempoMistakeEntry({
    required this.measureIndex,
    required this.sliceIndex,
    required this.clef,
    required List<int> expectedMidiNotes,
    required List<int> playedMidiNotes,
    this.timingOffsetMs,
    this.isWrongPitch = false,
  }) : expectedMidiNotes = List<int>.unmodifiable(expectedMidiNotes),
       playedMidiNotes = List<int>.unmodifiable(playedMidiNotes);

  final int measureIndex;
  final int sliceIndex;
  final Clef clef;
  final List<int> expectedMidiNotes;
  final List<int> playedMidiNotes;
  final int? timingOffsetMs;
  final bool isWrongPitch;
}

/// Completed Tempo-Mode run metrics and per-slice grades.
final class TempoRunSummary {
  TempoRunSummary({
    required this.totalTargets,
    required this.onTimeCount,
    required this.offBeatCount,
    required this.missedCount,
    required this.wrongNotesCount,
    required this.averageAbsOffsetMs,
    required Map<int, TimingHitGrade> hitGradesBySliceIndex,
    required Map<int, TempoMeasureStats> measureStats,
    required List<TempoMistakeEntry> mistakes,
  }) : hitGradesBySliceIndex = Map<int, TimingHitGrade>.unmodifiable(
         hitGradesBySliceIndex,
       ),
       measureStats = Map<int, TempoMeasureStats>.unmodifiable(measureStats),
       mistakes = List<TempoMistakeEntry>.unmodifiable(mistakes);

  final int totalTargets;
  final int onTimeCount;
  final int offBeatCount;
  final int missedCount;
  final int wrongNotesCount;
  final int? averageAbsOffsetMs;
  final Map<int, TimingHitGrade> hitGradesBySliceIndex;
  final Map<int, TempoMeasureStats> measureStats;
  final List<TempoMistakeEntry> mistakes;

  double get hitAccuracy =>
      totalTargets == 0 ? 1.0 : (onTimeCount + offBeatCount) / totalTargets;

  double get timingAccuracy => totalTargets == 0
      ? 1.0
      : (onTimeCount + (offBeatCount * 0.5)) / totalTargets;
}
