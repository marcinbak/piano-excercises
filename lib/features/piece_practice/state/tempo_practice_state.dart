import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/features/piece_practice/domain/tempo_mode_evaluator.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Family key scoping a `TempoPracticeController` to a variant, [Score], and route.
final class TempoSessionKey {
  const TempoSessionKey({
    required this.variantId,
    required this.score,
    this.routeId = 0,
    this.defaultTolerance = TimingTolerance.standard,
  });

  final String variantId;
  final Score score;
  final int routeId;
  final TimingTolerance defaultTolerance;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TempoSessionKey &&
            other.variantId == variantId &&
            other.routeId == routeId &&
            identical(other.score, score));
  }

  @override
  int get hashCode => Object.hash(variantId, routeId, identityHashCode(score));
}

/// Lifecycle status of a Tempo-Mode practice session.
enum TempoSessionStatus {
  idle,
  countingIn,
  playing,
  paused,
  completed,
  noPlayableNotes,
}

/// Immutable state snapshot for Tempo-Mode metronome count-in and timing evaluation.
final class TempoPracticeState {
  TempoPracticeState({
    this.isEnabled = false,
    this.status = TempoSessionStatus.idle,
    this.tolerance = TimingTolerance.standard,
    this.tempoScale = 1.0,
    this.loopRange,
    this.activeSliceOrdinal,
    this.activeSliceIndex,
    this.activeMeasureNumber = 0,
    this.effectiveBpm = 100,
    this.countInBeat,
    this.countInTotalBeats,
    this.countInBeatLabel,
    Map<int, TimingHitGrade> sliceHitGrades = const <int, TimingHitGrade>{},
    this.wrongOverlaySliceIndex,
    List<StaffNote> wrongPlayedNotes = const <StaffNote>[],
    this.isMidiDisconnected = false,
    this.isPausedByUser = false,
    this.lastSummary,
    this.runId = 0,
    this.onTimeCount = 0,
    this.offBeatCount = 0,
    this.missedCount = 0,
  }) : sliceHitGrades = Map<int, TimingHitGrade>.unmodifiable(sliceHitGrades),
       wrongPlayedNotes = List<StaffNote>.unmodifiable(wrongPlayedNotes);

  factory TempoPracticeState.initial({
    TimingTolerance tolerance = TimingTolerance.standard,
  }) => TempoPracticeState(tolerance: tolerance);

  final bool isEnabled;
  final TempoSessionStatus status;
  final TimingTolerance tolerance;
  final double tempoScale;
  final MeasureLoopRange? loopRange;
  final int? activeSliceOrdinal;
  final int? activeSliceIndex;
  final int activeMeasureNumber;
  final int effectiveBpm;
  final int? countInBeat;
  final int? countInTotalBeats;
  final String? countInBeatLabel;
  final Map<int, TimingHitGrade> sliceHitGrades;
  final int? wrongOverlaySliceIndex;
  final List<StaffNote> wrongPlayedNotes;
  final bool isMidiDisconnected;
  final bool isPausedByUser;
  final TempoRunSummary? lastSummary;
  final int runId;
  final int onTimeCount;
  final int offBeatCount;
  final int missedCount;

  int get speedPercent => (tempoScale * 100).round();

  bool get isRunning =>
      isEnabled &&
      (status == TempoSessionStatus.countingIn ||
          status == TempoSessionStatus.playing);

  bool get isCountingIn => isEnabled && status == TempoSessionStatus.countingIn;

  bool get isCompleted => isEnabled && status == TempoSessionStatus.completed;

  bool get isPaused => isEnabled && status == TempoSessionStatus.paused;

  TempoPracticeState copyWith({
    bool? isEnabled,
    TempoSessionStatus? status,
    TimingTolerance? tolerance,
    double? tempoScale,
    MeasureLoopRange? loopRange,
    bool clearLoopRange = false,
    int? activeSliceOrdinal,
    int? activeSliceIndex,
    bool clearActiveSlice = false,
    int? activeMeasureNumber,
    int? effectiveBpm,
    int? countInBeat,
    int? countInTotalBeats,
    String? countInBeatLabel,
    bool clearCountIn = false,
    Map<int, TimingHitGrade>? sliceHitGrades,
    int? wrongOverlaySliceIndex,
    List<StaffNote>? wrongPlayedNotes,
    bool clearWrongOverlay = false,
    bool? isMidiDisconnected,
    bool? isPausedByUser,
    TempoRunSummary? lastSummary,
    bool clearSummary = false,
    int? runId,
    int? onTimeCount,
    int? offBeatCount,
    int? missedCount,
  }) {
    return TempoPracticeState(
      isEnabled: isEnabled ?? this.isEnabled,
      status: status ?? this.status,
      tolerance: tolerance ?? this.tolerance,
      tempoScale: tempoScale ?? this.tempoScale,
      loopRange: clearLoopRange ? null : (loopRange ?? this.loopRange),
      activeSliceOrdinal: clearActiveSlice
          ? null
          : (activeSliceOrdinal ?? this.activeSliceOrdinal),
      activeSliceIndex: clearActiveSlice
          ? null
          : (activeSliceIndex ?? this.activeSliceIndex),
      activeMeasureNumber: activeMeasureNumber ?? this.activeMeasureNumber,
      effectiveBpm: effectiveBpm ?? this.effectiveBpm,
      countInBeat: clearCountIn ? null : (countInBeat ?? this.countInBeat),
      countInTotalBeats: clearCountIn
          ? null
          : (countInTotalBeats ?? this.countInTotalBeats),
      countInBeatLabel: clearCountIn
          ? null
          : (countInBeatLabel ?? this.countInBeatLabel),
      sliceHitGrades: sliceHitGrades ?? this.sliceHitGrades,
      wrongOverlaySliceIndex: clearWrongOverlay
          ? null
          : (wrongOverlaySliceIndex ?? this.wrongOverlaySliceIndex),
      wrongPlayedNotes: clearWrongOverlay
          ? const <StaffNote>[]
          : (wrongPlayedNotes ?? this.wrongPlayedNotes),
      isMidiDisconnected: isMidiDisconnected ?? this.isMidiDisconnected,
      isPausedByUser: isPausedByUser ?? this.isPausedByUser,
      lastSummary: clearSummary ? null : (lastSummary ?? this.lastSummary),
      runId: runId ?? this.runId,
      onTimeCount: onTimeCount ?? this.onTimeCount,
      offBeatCount: offBeatCount ?? this.offBeatCount,
      missedCount: missedCount ?? this.missedCount,
    );
  }
}
