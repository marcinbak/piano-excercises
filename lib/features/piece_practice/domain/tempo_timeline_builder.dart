import 'dart:math' as math;

import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/features/piece_practice/domain/metronome_clock.dart';
import 'package:piano_exercises/features/piece_practice/domain/polyphonic_evaluator.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_practice_navigator.dart';
import 'package:piano_exercises/features/piece_practice/domain/tempo_mode_models.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Compiled Tempo-Mode slice timeline and target sequence for one score scope.
final class TempoTimelinePlan {
  const TempoTimelinePlan({
    required this.countInDurationMs,
    required this.performanceEndMs,
    required this.timelineSlices,
    required this.targets,
  });

  final int countInDurationMs;
  final int performanceEndMs;
  final List<TempoTimelineSlice> timelineSlices;
  final List<TempoSliceTarget> targets;
}

/// Pure-Dart compiler building bounded Tempo-Mode slice windows and targets from a [Score].
abstract final class TempoTimelineBuilder {
  /// Compiles a [TempoTimelinePlan] bounded by [MetronomeClock.maxScheduleDurationUs].
  static TempoTimelinePlan build({
    required Score score,
    required HandMode handMode,
    MeasureLoopRange? loopRange,
    double tempoScale = 1.0,
    int defaultBpm = 100,
    int? countInDurationMsOverride,
  }) {
    final clock = MetronomeClock.forScore(
      score,
      loopRange: loopRange,
      tempoScale: tempoScale,
      defaultBpm: defaultBpm,
    );
    final countInMs = math.min(
      countInDurationMsOverride ?? clock.countInDurationMs,
      MetronomeClock.maxScheduleDurationUs ~/ 1000,
    );
    final timelineSlices = <TempoTimelineSlice>[];
    final targets = <TempoSliceTarget>[];
    if (score.measures.isEmpty) {
      return TempoTimelinePlan(
        countInDurationMs: countInMs,
        performanceEndMs: countInMs,
        timelineSlices: timelineSlices,
        targets: targets,
      );
    }

    final safeScale = (tempoScale.isFinite && tempoScale > 0)
        ? tempoScale
        : 1.0;
    final clampedLoop = loopRange?.clampToMeasureCount(score.measures.length);
    final startM = clampedLoop?.startMeasureIndex ?? 0;
    final endM = clampedLoop?.endMeasureIndex ?? (score.measures.length - 1);
    final endUs = _collectTimelineTargets(
      score: score,
      handMode: handMode,
      scope: (
        startMeasure: startM,
        endMeasure: endM,
        defaultBpm: defaultBpm,
        safeScale: safeScale,
        countInMs: countInMs,
      ),
      timelineSlices: timelineSlices,
      targets: targets,
    );

    return TempoTimelinePlan(
      countInDurationMs: countInMs,
      performanceEndMs: endUs ~/ 1000,
      timelineSlices: timelineSlices,
      targets: targets,
    );
  }

  static int _collectTimelineTargets({
    required Score score,
    required HandMode handMode,
    required ({
      int startMeasure,
      int endMeasure,
      int defaultBpm,
      double safeScale,
      int countInMs,
    })
    scope,
    required List<TempoTimelineSlice> timelineSlices,
    required List<TempoSliceTarget> targets,
  }) {
    var activeKey = score.scale.keySignature;
    var activeBpm = score.initialTempo?.bpm ?? scope.defaultBpm;
    var ordinal = 0;
    for (var m = 0; m < scope.startMeasure; m += 1) {
      activeKey = score.measures[m].keySignature ?? activeKey;
      activeBpm = score.measures[m].tempoMark?.bpm ?? activeBpm;
      ordinal += score.measures[m].slices.length;
    }

    var cursorUs = math.min(
      scope.countInMs * 1000,
      MetronomeClock.maxScheduleDurationUs,
    );
    for (var m = scope.startMeasure; m <= scope.endMeasure; m += 1) {
      if (cursorUs >= MetronomeClock.maxScheduleDurationUs) {
        break;
      }
      final measure = score.measures[m];
      activeKey = measure.keySignature ?? activeKey;
      activeBpm = measure.tempoMark?.bpm ?? activeBpm;
      final scaledBpm = (activeBpm * scope.safeScale).clamp(15.0, 999.0);
      final usPerQuarter = 60000000.0 / scaledBpm;

      for (final slice in measure.slices) {
        final sliceOrd = ordinal++;
        if (cursorUs >= MetronomeClock.maxScheduleDurationUs) {
          break;
        }
        final remainingUs = MetronomeClock.maxScheduleDurationUs - cursorUs;
        final rawDurUs = math.max(
          1000,
          (slice.beatDuration.toDouble * usPerQuarter).round(),
        );
        final durUs = math.min(remainingUs, rawDurUs);
        final startMs = cursorUs ~/ 1000;
        final endMs = (cursorUs + durUs) ~/ 1000;
        timelineSlices.add(
          TempoTimelineSlice(
            sliceOrdinal: sliceOrd,
            sliceIndex: slice.sliceIndex,
            measureNumber: slice.measureNumber,
            startMs: startMs,
            endMs: endMs,
          ),
        );
        if (ScorePracticeNavigator.isPlayableSlice(slice, handMode)) {
          targets.add(
            _buildSliceTarget(
              slice: slice,
              handMode: handMode,
              timing: (
                targetIndex: targets.length,
                sliceOrdinal: sliceOrd,
                measureIndex: m,
                startMs: startMs,
                endMs: endMs,
              ),
              activeKey: activeKey,
            ),
          );
        }
        cursorUs += durUs;
      }
    }
    return cursorUs;
  }

  static TempoSliceTarget _buildSliceTarget({
    required ScoreSlice slice,
    required HandMode handMode,
    required ({
      int targetIndex,
      int sliceOrdinal,
      int measureIndex,
      int startMs,
      int endMs,
    })
    timing,
    required KeySignature activeKey,
  }) {
    final req = <MidiNote>{
      for (final n in ScorePracticeNavigator.requiredNotesFor(slice, handMode))
        n.midiNote,
    };
    final sus = <MidiNote>{
      for (final n in ScorePracticeNavigator.sustainedNotesFor(slice, handMode))
        n.midiNote,
    }.difference(req);
    return TempoSliceTarget(
      targetIndex: timing.targetIndex,
      sliceOrdinal: timing.sliceOrdinal,
      sliceIndex: slice.sliceIndex,
      measureIndex: timing.measureIndex,
      measureNumber: slice.measureNumber,
      expectedOnsetMs: timing.startMs,
      sliceEndMs: timing.endMs,
      requiredPitches: req,
      sustainedPitches: sus,
      clef: PolyphonicEvaluator.referenceClefForSlice(slice, handMode),
      activeKeySignature: activeKey,
    );
  }
}
