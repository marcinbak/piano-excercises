import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Coaching action emitted at the end of a Tempo-Mode loop.
enum TempoCoachActionKind {
  rampWeakSection,
  rampStepUp,
  advanceToNextSection,
  advanceToNextStage,
  pieceCompleted,
  offerWaitModeFallback,
}

/// Mistake or timing offset recorded during a Tempo-Mode loop.
final class TempoLoopMistake {
  TempoLoopMistake({
    required this.measureIndex,
    required this.sliceIndex,
    required this.clef,
    required List<int> expectedMidiNotes,
    required List<int> playedMidiNotes,
    this.timingOffsetMs,
  }) : expectedMidiNotes = List<int>.unmodifiable(expectedMidiNotes),
       playedMidiNotes = List<int>.unmodifiable(playedMidiNotes);

  final int measureIndex;
  final int sliceIndex;
  final Clef clef;
  final List<int> expectedMidiNotes;
  final List<int> playedMidiNotes;
  final int? timingOffsetMs;
}

/// Per-measure Tempo-Mode grading counts for weak-bar detection.
final class TempoLoopMeasureStats {
  const TempoLoopMeasureStats({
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

/// Pure-Dart summary of a completed Tempo-Mode loop.
final class TempoLoopSummary {
  TempoLoopSummary({
    required this.speedPercent,
    required this.tolerance,
    required this.totalTargets,
    required this.onTimeCount,
    required this.offBeatCount,
    required this.missedCount,
    required this.wrongNotesCount,
    this.averageAbsOffsetMs,
    Map<int, TempoLoopMeasureStats> measureStats =
        const <int, TempoLoopMeasureStats>{},
    List<TempoLoopMistake> mistakes = const <TempoLoopMistake>[],
  }) : measureStats = Map<int, TempoLoopMeasureStats>.unmodifiable(
         measureStats,
       ),
       mistakes = List<TempoLoopMistake>.unmodifiable(mistakes);

  static const double passHitThreshold = 0.85;
  static const double passTimingThreshold = 0.80;

  final int speedPercent;
  final TimingTolerancePreset tolerance;
  final int totalTargets;
  final int onTimeCount;
  final int offBeatCount;
  final int missedCount;
  final int wrongNotesCount;
  final int? averageAbsOffsetMs;
  final Map<int, TempoLoopMeasureStats> measureStats;
  final List<TempoLoopMistake> mistakes;

  double get hitAccuracy =>
      totalTargets == 0 ? 1.0 : (onTimeCount + offBeatCount) / totalTargets;

  double get timingAccuracy => totalTargets == 0
      ? 1.0
      : (onTimeCount + (offBeatCount * 0.5)) / totalTargets;

  bool get isCleanTempoPass =>
      hitAccuracy >= passHitThreshold && timingAccuracy >= passTimingThreshold;
}

/// Tempo-Mode ramp progression and Wait-Mode fallback metadata attached to coach results.
final class TempoCoachDetails {
  const TempoCoachDetails({
    required this.tempoActionKind,
    required this.summary,
    required this.currentSpeedPercent,
    required this.nextSpeedPercent,
    required this.consecutiveFailures,
    required this.tempoMastered,
    required this.offerWaitModeFallback,
  });

  static const List<int> defaultRampSteps = <int>[70, 85, 100];

  final TempoCoachActionKind tempoActionKind;
  final TempoLoopSummary summary;
  final int currentSpeedPercent;
  final int nextSpeedPercent;
  final int consecutiveFailures;
  final bool tempoMastered;
  final bool offerWaitModeFallback;

  List<int> get rampSteps => defaultRampSteps;
}
