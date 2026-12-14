import 'dart:math' as math;

import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/features/piece_practice/domain/metronome_clock.dart';
import 'package:piano_exercises/features/piece_practice/domain/polyphonic_evaluator.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_practice_navigator.dart';
import 'package:piano_exercises/features/piece_practice/domain/tempo_mode_models.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/shared/music/music.dart';

export 'package:piano_exercises/features/piece_practice/domain/tempo_mode_models.dart';

/// Pure-Dart rolling-playhead Tempo-Mode evaluator with local `±1` slice resync.
final class TempoModeEvaluator {
  TempoModeEvaluator._({
    required this.tolerance,
    required this.countInDurationMs,
    required this.performanceEndMs,
    required List<TempoTimelineSlice> timelineSlices,
    required List<TempoSliceTarget> targets,
  }) : timelineSlices = List<TempoTimelineSlice>.unmodifiable(timelineSlices),
       targets = List<TempoSliceTarget>.unmodifiable(targets),
       _targetGrades = List<TimingHitGrade?>.filled(targets.length, null);

  /// Compiles a Tempo-Mode schedule and target list for [score] in [loopRange].
  factory TempoModeEvaluator.forScore({
    required Score score,
    required HandMode handMode,
    required TimingTolerance tolerance,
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
    final countInMs = countInDurationMsOverride ?? clock.countInDurationMs;
    final safeScale = (tempoScale.isFinite && tempoScale > 0)
        ? tempoScale
        : 1.0;

    final timelineSlices = <TempoTimelineSlice>[];
    final targets = <TempoSliceTarget>[];
    if (score.measures.isEmpty) {
      return TempoModeEvaluator._(
        tolerance: tolerance,
        countInDurationMs: countInMs,
        performanceEndMs: countInMs,
        timelineSlices: timelineSlices,
        targets: targets,
      );
    }

    final clampedLoop = loopRange?.clampToMeasureCount(score.measures.length);
    final startM = clampedLoop?.startMeasureIndex ?? 0;
    final endM = clampedLoop?.endMeasureIndex ?? (score.measures.length - 1);

    var activeKey = score.scale.keySignature;
    var activeBpm = score.initialTempo?.bpm ?? defaultBpm;
    var ordinal = 0;
    for (var m = 0; m < startM; m += 1) {
      activeKey = score.measures[m].keySignature ?? activeKey;
      activeBpm = score.measures[m].tempoMark?.bpm ?? activeBpm;
      ordinal += score.measures[m].slices.length;
    }

    var cursorUs = countInMs * 1000;
    for (var m = startM; m <= endM; m += 1) {
      final measure = score.measures[m];
      activeKey = measure.keySignature ?? activeKey;
      activeBpm = measure.tempoMark?.bpm ?? activeBpm;
      final scaledBpm = (activeBpm * safeScale).clamp(15.0, 999.0);
      final usPerQuarter = 60000000.0 / scaledBpm;

      for (final slice in measure.slices) {
        final sliceOrd = ordinal++;
        final durUs = math.max(
          1000,
          (slice.beatDuration.toDouble * usPerQuarter).round(),
        );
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
          final req = <MidiNote>{
            for (final n in ScorePracticeNavigator.requiredNotesFor(
              slice,
              handMode,
            ))
              n.midiNote,
          };
          final sus = <MidiNote>{
            for (final n in ScorePracticeNavigator.sustainedNotesFor(
              slice,
              handMode,
            ))
              n.midiNote,
          }.difference(req);
          targets.add(
            TempoSliceTarget(
              targetIndex: targets.length,
              sliceOrdinal: sliceOrd,
              sliceIndex: slice.sliceIndex,
              measureIndex: m,
              measureNumber: slice.measureNumber,
              expectedOnsetMs: startMs,
              sliceEndMs: endMs,
              requiredPitches: req,
              sustainedPitches: sus,
              clef: PolyphonicEvaluator.referenceClefForSlice(slice, handMode),
              activeKeySignature: activeKey,
            ),
          );
        }
        cursorUs += durUs;
      }
    }

    return TempoModeEvaluator._(
      tolerance: tolerance,
      countInDurationMs: countInMs,
      performanceEndMs: cursorUs ~/ 1000,
      timelineSlices: timelineSlices,
      targets: targets,
    );
  }

  final TimingTolerance tolerance;
  final int countInDurationMs;
  final int performanceEndMs;
  final List<TempoTimelineSlice> timelineSlices;
  final List<TempoSliceTarget> targets;
  final List<TimingHitGrade?> _targetGrades;

  final Map<int, TimingHitGrade> _gradesBySliceIndex = <int, TimingHitGrade>{};
  final List<TempoEvaluationEvent> _events = <TempoEvaluationEvent>[];
  final List<TempoMistakeEntry> _mistakes = <TempoMistakeEntry>[];
  final Set<MidiNote> _partialPitches = <MidiNote>{};
  int? _partialStartMs;
  int _cursor = 0;
  int _onTimeCount = 0;
  int _offBeatCount = 0;
  int _missedCount = 0;
  int _wrongSliceCount = 0;
  int _absOffsetSum = 0;
  int _offsetSampleCount = 0;
  bool _isCompleted = false;

  bool get hasTargets => targets.isNotEmpty;
  bool get isCompleted => _isCompleted;
  int get onTimeCount => _onTimeCount;
  int get offBeatCount => _offBeatCount;
  int get missedCount => _missedCount;
  Map<int, TimingHitGrade> get hitGradesBySliceIndex =>
      Map<int, TimingHitGrade>.unmodifiable(_gradesBySliceIndex);

  int get runEndMs {
    if (targets.isEmpty) {
      return countInDurationMs;
    }
    if (_cursor >= targets.length) {
      return performanceEndMs;
    }
    return math.max(
      performanceEndMs,
      targets.last.expectedOnsetMs + tolerance.offBeatWindowMs,
    );
  }

  /// Active playhead [TempoTimelineSlice] at [elapsedMs].
  TempoTimelineSlice? playheadAt(int elapsedMs) {
    if (timelineSlices.isEmpty) {
      return null;
    }
    if (elapsedMs < countInDurationMs) {
      return targets.isNotEmpty
          ? TempoTimelineSlice(
              sliceOrdinal: targets.first.sliceOrdinal,
              sliceIndex: targets.first.sliceIndex,
              measureNumber: targets.first.measureNumber,
              startMs: targets.first.expectedOnsetMs,
              endMs: targets.first.sliceEndMs,
            )
          : timelineSlices.first;
    }
    var low = 0;
    var high = timelineSlices.length - 1;
    while (low <= high) {
      final mid = (low + high) >> 1;
      final win = timelineSlices[mid];
      if (elapsedMs < win.startMs) {
        high = mid - 1;
      } else if (elapsedMs >= win.endMs) {
        low = mid + 1;
      } else {
        return win;
      }
    }
    return elapsedMs < timelineSlices.first.startMs
        ? timelineSlices.first
        : timelineSlices.last;
  }

  /// Advances playhead clock to [elapsedMs], expiring missed windows and completing on bar end.
  List<TempoEvaluationEvent> advanceTo(int elapsedMs) {
    if (_isCompleted || targets.isEmpty) {
      _isCompleted = targets.isEmpty;
      return const <TempoEvaluationEvent>[];
    }
    final emitted = <TempoEvaluationEvent>[];
    while (_cursor < targets.length) {
      final target = targets[_cursor];
      if (elapsedMs <= target.expectedOnsetMs + tolerance.offBeatWindowMs) {
        break;
      }
      emitted.add(_expireTarget(target, timestampMs: elapsedMs));
    }
    if (elapsedMs >= runEndMs) {
      while (_cursor < targets.length) {
        emitted.add(_expireTarget(targets[_cursor], timestampMs: elapsedMs));
      }
      _isCompleted = true;
    }
    return emitted;
  }

  /// Grades [playedPitches] struck at [flushElapsedMs] with local `±1` slice resync.
  TempoChordOutcome onChordFlush({
    required Set<MidiNote> playedPitches,
    required int flushElapsedMs,
  }) {
    final emitted = <TempoEvaluationEvent>[...advanceTo(flushElapsedMs)];
    if (_isCompleted || _cursor >= targets.length || playedPitches.isEmpty) {
      return TempoChordOutcome(events: emitted);
    }

    final cur = targets[_cursor];
    final next = (_cursor + 1 < targets.length) ? targets[_cursor + 1] : null;
    final curInWindow = tolerance.isWithinWindow(
      flushElapsedMs - cur.expectedOnsetMs,
    );
    final nextInWindow =
        next != null &&
        tolerance.isWithinWindow(flushElapsedMs - next.expectedOnsetMs);

    final curCleanMatch =
        curInWindow && _hasZeroWrongPitches(cur, playedPitches);
    final nextFullMatch =
        nextInWindow && _isFullPitchMatch(next, playedPitches);

    if (nextFullMatch &&
        (!curCleanMatch ||
            (flushElapsedMs - next.expectedOnsetMs).abs() <
                (flushElapsedMs - cur.expectedOnsetMs).abs())) {
      emitted.add(_expireTarget(cur, timestampMs: flushElapsedMs));
      emitted.add(
        _gradeMatchedTarget(
          next,
          playedPitches: playedPitches,
          strikeElapsedMs: flushElapsedMs,
        ),
      );
      return TempoChordOutcome(events: emitted);
    }

    if (curCleanMatch) {
      _partialStartMs ??= flushElapsedMs;
      _partialPitches.addAll(playedPitches);
      if (_partialPitches.containsAll(cur.requiredPitches)) {
        final combined = Set<MidiNote>.of(_partialPitches);
        final strikeMs = _partialStartMs!;
        emitted.add(
          _gradeMatchedTarget(
            cur,
            playedPitches: combined,
            strikeElapsedMs: strikeMs,
          ),
        );
      }
      return TempoChordOutcome(events: emitted);
    }

    if (_cursor > 0) {
      final prev = targets[_cursor - 1];
      final trailingLimit = (tolerance.offBeatWindowMs * 1.5).round();
      if (flushElapsedMs - prev.expectedOnsetMs <= trailingLimit &&
          flushElapsedMs < cur.expectedOnsetMs - tolerance.onTimeWindowMs &&
          _isFullPitchMatch(prev, playedPitches)) {
        return TempoChordOutcome(events: emitted);
      }
    }

    if (flushElapsedMs < cur.expectedOnsetMs - tolerance.offBeatWindowMs) {
      return TempoChordOutcome(events: emitted);
    }

    final wrongPitches = playedPitches.difference(cur.allowedPitches);
    final sortedWrong = wrongPitches.toList(growable: false)..sort();
    final wrongStaffNotes = <StaffNote>[
      for (final midi in sortedWrong)
        PolyphonicEvaluator.spellMidiNoteForScore(
          midiNote: midi,
          referenceClef: cur.clef,
          activeKeySignature: cur.activeKeySignature,
        ),
    ];
    final offsetMs = flushElapsedMs - cur.expectedOnsetMs;
    _wrongSliceCount += 1;
    emitted.add(
      _recordMissedTarget(
        cur,
        playedPitches: playedPitches,
        wrongPitches: wrongPitches,
        wrongStaffNotes: wrongStaffNotes,
        timingOffsetMs: offsetMs,
        timestampMs: flushElapsedMs,
      ),
    );
    return TempoChordOutcome(
      events: emitted,
      wrongStaffNotes: wrongStaffNotes,
      wrongSliceIndex: cur.sliceIndex,
    );
  }

  /// Summarizes all graded targets, per-measure weakness scores, and mistake entries.
  TempoRunSummary buildSummary() {
    final statsByMeasure = <int, _MutableMeasureStats>{};
    for (var i = 0; i < targets.length; i += 1) {
      final t = targets[i];
      final grade = _targetGrades[i] ?? TimingHitGrade.missed;
      final bucket = statsByMeasure.putIfAbsent(
        t.measureIndex,
        () => _MutableMeasureStats(),
      );
      switch (grade) {
        case TimingHitGrade.onTime:
          bucket.onTime += 1;
        case TimingHitGrade.offBeat:
          bucket.offBeat += 1;
        case TimingHitGrade.missed:
          bucket.missed += 1;
      }
    }
    for (final m in _mistakes) {
      if (m.isWrongPitch) {
        statsByMeasure
                .putIfAbsent(m.measureIndex, () => _MutableMeasureStats())
                .wrong +=
            1;
      }
    }
    return TempoRunSummary(
      totalTargets: targets.length,
      onTimeCount: _onTimeCount,
      offBeatCount: _offBeatCount,
      missedCount: _missedCount,
      wrongNotesCount: _wrongSliceCount,
      averageAbsOffsetMs: _offsetSampleCount == 0
          ? null
          : (_absOffsetSum / _offsetSampleCount).round(),
      hitGradesBySliceIndex: _gradesBySliceIndex,
      measureStats: <int, TempoMeasureStats>{
        for (final e in statsByMeasure.entries)
          e.key: TempoMeasureStats(
            measureIndex: e.key,
            onTimeCount: e.value.onTime,
            offBeatCount: e.value.offBeat,
            missedCount: e.value.missed,
            wrongCount: e.value.wrong,
          ),
      },
      mistakes: _mistakes,
    );
  }

  static bool _hasZeroWrongPitches(
    TempoSliceTarget target,
    Set<MidiNote> played,
  ) =>
      played.difference(target.allowedPitches).isEmpty &&
      played.intersection(target.requiredPitches).isNotEmpty;

  static bool _isFullPitchMatch(
    TempoSliceTarget target,
    Set<MidiNote> played,
  ) =>
      played.difference(target.allowedPitches).isEmpty &&
      played.containsAll(target.requiredPitches);

  TempoEvaluationEvent _gradeMatchedTarget(
    TempoSliceTarget target, {
    required Set<MidiNote> playedPitches,
    required int strikeElapsedMs,
  }) {
    final offsetMs = strikeElapsedMs - target.expectedOnsetMs;
    final grade = tolerance.gradeOffsetMs(offsetMs);
    _clearPartialAndAdvance(target, grade);
    _absOffsetSum += offsetMs.abs();
    _offsetSampleCount += 1;
    if (grade == TimingHitGrade.onTime) {
      _onTimeCount += 1;
    } else if (grade == TimingHitGrade.offBeat) {
      _offBeatCount += 1;
      _mistakes.add(
        TempoMistakeEntry(
          measureIndex: target.measureIndex,
          sliceIndex: target.sliceIndex,
          clef: target.clef,
          expectedMidiNotes: _sortedMidiNumbers(target.requiredPitches),
          playedMidiNotes: _sortedMidiNumbers(playedPitches),
          timingOffsetMs: offsetMs,
        ),
      );
    } else {
      _missedCount += 1;
    }
    final event = TempoEvaluationEvent(
      targetIndex: target.targetIndex,
      sliceOrdinal: target.sliceOrdinal,
      sliceIndex: target.sliceIndex,
      measureIndex: target.measureIndex,
      measureNumber: target.measureNumber,
      grade: grade,
      timingOffsetMs: offsetMs,
      clef: target.clef,
      expectedPitches: target.requiredPitches,
      playedPitches: playedPitches,
      wrongPitches: const <MidiNote>{},
      missingPitches: const <MidiNote>{},
      wrongStaffNotes: const <StaffNote>[],
      timestampMs: strikeElapsedMs,
    );
    _events.add(event);
    return event;
  }

  TempoEvaluationEvent _expireTarget(
    TempoSliceTarget target, {
    required int timestampMs,
  }) {
    return _recordMissedTarget(
      target,
      playedPitches: const <MidiNote>{},
      wrongPitches: const <MidiNote>{},
      wrongStaffNotes: const <StaffNote>[],
      timingOffsetMs: null,
      timestampMs: timestampMs,
    );
  }

  TempoEvaluationEvent _recordMissedTarget(
    TempoSliceTarget target, {
    required Set<MidiNote> playedPitches,
    required Set<MidiNote> wrongPitches,
    required List<StaffNote> wrongStaffNotes,
    required int? timingOffsetMs,
    required int timestampMs,
  }) {
    _clearPartialAndAdvance(target, TimingHitGrade.missed);
    _missedCount += 1;
    final missing = target.requiredPitches.difference(playedPitches);
    _mistakes.add(
      TempoMistakeEntry(
        measureIndex: target.measureIndex,
        sliceIndex: target.sliceIndex,
        clef: target.clef,
        expectedMidiNotes: _sortedMidiNumbers(target.requiredPitches),
        playedMidiNotes: _sortedMidiNumbers(playedPitches),
        timingOffsetMs: timingOffsetMs,
        isWrongPitch: wrongPitches.isNotEmpty,
      ),
    );
    final event = TempoEvaluationEvent(
      targetIndex: target.targetIndex,
      sliceOrdinal: target.sliceOrdinal,
      sliceIndex: target.sliceIndex,
      measureIndex: target.measureIndex,
      measureNumber: target.measureNumber,
      grade: TimingHitGrade.missed,
      timingOffsetMs: timingOffsetMs,
      clef: target.clef,
      expectedPitches: target.requiredPitches,
      playedPitches: playedPitches,
      wrongPitches: wrongPitches,
      missingPitches: missing,
      wrongStaffNotes: wrongStaffNotes,
      timestampMs: timestampMs,
    );
    _events.add(event);
    return event;
  }

  void _clearPartialAndAdvance(TempoSliceTarget target, TimingHitGrade grade) {
    _partialPitches.clear();
    _partialStartMs = null;
    _targetGrades[target.targetIndex] = grade;
    _gradesBySliceIndex[target.sliceIndex] = grade;
    _cursor = target.targetIndex + 1;
  }

  static List<int> _sortedMidiNumbers(Set<MidiNote> notes) =>
      notes.map((n) => n.number).toList(growable: false)..sort();
}

final class _MutableMeasureStats {
  int onTime = 0;
  int offBeat = 0;
  int missed = 0;
  int wrong = 0;
}
