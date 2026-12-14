import 'dart:math' as math;

import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry_models.dart';

export 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry_models.dart';

/// Pause-aware Wait-Mode pitch error and hesitation (`>1500ms`) telemetry tracker.
final class WaitModeTelemetry {
  WaitModeTelemetry({
    this.hesitationThresholdMs = defaultHesitationThresholdMs,
    this.cleanAccuracyThreshold = defaultCleanAccuracyThreshold,
    this.maxCleanPassStalls = defaultMaxCleanPassStalls,
    this.maxMistakesPerRun = defaultMaxMistakesPerRun,
  });

  static const int defaultHesitationThresholdMs = 1500;
  static const double defaultCleanAccuracyThreshold = 0.90;
  static const int defaultMaxCleanPassStalls = 1;
  static const int defaultMaxMistakesPerRun = 200;

  final int hesitationThresholdMs;
  final double cleanAccuracyThreshold;
  final int maxCleanPassStalls;
  final int maxMistakesPerRun;

  int _expectedSliceCount = 0;
  int? _currentSliceOrdinal;
  int? _sliceStartedAtMs;
  int _accumulatedSliceMs = 0;
  bool _isPaused = false;
  int _wrongEventsCount = 0;
  int _stallsCount = 0;

  final Set<int> _matchedOrdinals = <int>{};
  final Set<int> _stalledOrdinals = <int>{};
  final Map<int, int> _measureWrong = <int, int>{};
  final Map<int, int> _measureStalls = <int, int>{};
  final Map<int, int> _measureTotalHesitation = <int, int>{};
  final Map<int, int> _measureMaxHesitation = <int, int>{};
  final List<WaitModeMistakeLogEntry> _mistakes = <WaitModeMistakeLogEntry>[];

  bool get isPaused => _isPaused;
  int get wrongNotesCount => _wrongEventsCount;
  int get stallsCount => _stallsCount;
  int get matchedSliceCount => _matchedOrdinals.length;

  /// Starts or resets telemetry for a run expecting [expectedSliceCount] playable slices.
  void startRun({
    required int expectedSliceCount,
    required int nowMs,
    int? initialSliceOrdinal,
    bool paused = false,
  }) {
    _expectedSliceCount = math.max<int>(0, expectedSliceCount);
    _currentSliceOrdinal = initialSliceOrdinal;
    _accumulatedSliceMs = 0;
    _isPaused = paused;
    _sliceStartedAtMs = paused ? null : nowMs;
    _wrongEventsCount = 0;
    _stallsCount = 0;
    _matchedOrdinals.clear();
    _stalledOrdinals.clear();
    _measureWrong.clear();
    _measureStalls.clear();
    _measureTotalHesitation.clear();
    _measureMaxHesitation.clear();
    _mistakes.clear();
  }

  /// Pauses or resumes active hesitation accumulation without losing prior elapsed ms.
  void setPaused(bool paused, {required int nowMs}) {
    if (paused == _isPaused) {
      return;
    }
    if (paused) {
      if (_sliceStartedAtMs != null) {
        _accumulatedSliceMs += math.max<int>(0, nowMs - _sliceStartedAtMs!);
        _sliceStartedAtMs = null;
      }
      _isPaused = true;
      return;
    }
    _isPaused = false;
    _sliceStartedAtMs = nowMs;
  }

  /// Starts timing a newly activated slice (e.g. after a green match confirmation hold).
  void onSliceActivated(int? sliceOrdinal, {required int nowMs}) {
    _currentSliceOrdinal = sliceOrdinal;
    _accumulatedSliceMs = 0;
    _sliceStartedAtMs = _isPaused ? null : nowMs;
  }

  /// Resets the current slice hesitation clock when the user manually navigates.
  void onCursorMoved({required int? sliceOrdinal, required int nowMs}) {
    onSliceActivated(sliceOrdinal, nowMs: nowMs);
  }

  /// Processes one Wait-Mode evaluation sample.
  WaitModeSampleOutcome recordSample(WaitModeSample sample) {
    if (_isPaused) {
      return const WaitModeSampleOutcome(
        recordedWrong: false,
        recordedStall: false,
        hesitationMs: 0,
      );
    }
    if (_currentSliceOrdinal != sample.sliceOrdinal) {
      _currentSliceOrdinal = sample.sliceOrdinal;
      _accumulatedSliceMs = 0;
      _sliceStartedAtMs = sample.timestampMs;
    }
    final int elapsedMs =
        _accumulatedSliceMs +
        (_sliceStartedAtMs == null
            ? 0
            : math.max<int>(0, sample.timestampMs - _sliceStartedAtMs!));

    if (sample.isPartial) {
      return WaitModeSampleOutcome(
        recordedWrong: false,
        recordedStall: false,
        hesitationMs: elapsedMs,
      );
    }

    if (sample.isWrong) {
      _wrongEventsCount += 1;
      _measureWrong[sample.measureIndex] =
          (_measureWrong[sample.measureIndex] ?? 0) + 1;
      _appendMistake(sample, hesitationMs: elapsedMs);
      return WaitModeSampleOutcome(
        recordedWrong: true,
        recordedStall: false,
        hesitationMs: elapsedMs,
      );
    }

    var recordedStall = false;
    if (sample.isMatch) {
      _matchedOrdinals.add(sample.sliceOrdinal);
      if (elapsedMs > hesitationThresholdMs &&
          _stalledOrdinals.add(sample.sliceOrdinal)) {
        recordedStall = true;
        _stallsCount += 1;
        _measureStalls[sample.measureIndex] =
            (_measureStalls[sample.measureIndex] ?? 0) + 1;
        _measureTotalHesitation[sample.measureIndex] =
            (_measureTotalHesitation[sample.measureIndex] ?? 0) + elapsedMs;
        final prevMax = _measureMaxHesitation[sample.measureIndex] ?? 0;
        if (elapsedMs > prevMax) {
          _measureMaxHesitation[sample.measureIndex] = elapsedMs;
        }
        if (!_mistakes.any(
          (m) =>
              m.measureIndex == sample.measureIndex &&
              m.sliceIndex == sample.sliceIndex,
        )) {
          _appendMistake(sample, hesitationMs: elapsedMs);
        }
      }
      _currentSliceOrdinal = null;
      _accumulatedSliceMs = 0;
      _sliceStartedAtMs = sample.timestampMs;
    }

    return WaitModeSampleOutcome(
      recordedWrong: false,
      recordedStall: recordedStall,
      hesitationMs: elapsedMs,
    );
  }

  /// Summarizes accuracy, stall count, per-measure weakness scores, and mistake events.
  WaitModeRunSummary summarize() {
    final matched = _matchedOrdinals.length;
    final denominator =
        math.max<int>(_expectedSliceCount, matched) + _wrongEventsCount;
    final accuracy = denominator == 0 ? 0.0 : matched / denominator;
    final errorRate = (1.0 - accuracy).clamp(0.0, 1.0);
    final isCleanPass =
        _expectedSliceCount > 0 &&
        matched >= _expectedSliceCount &&
        accuracy >= cleanAccuracyThreshold &&
        _stallsCount <= maxCleanPassStalls;

    final measureKeys = <int>{
      ..._measureWrong.keys,
      ..._measureStalls.keys,
      ..._measureTotalHesitation.keys,
    };
    final measureStats = <int, MeasureTelemetryStats>{
      for (final m in measureKeys)
        m: MeasureTelemetryStats(
          measureIndex: m,
          wrongCount: _measureWrong[m] ?? 0,
          stallCount: _measureStalls[m] ?? 0,
          totalHesitationMs: _measureTotalHesitation[m] ?? 0,
          maxHesitationMs: _measureMaxHesitation[m] ?? 0,
        ),
    };

    return WaitModeRunSummary(
      expectedSliceCount: _expectedSliceCount,
      matchedSliceCount: matched,
      wrongNotesCount: _wrongEventsCount,
      stallsCount: _stallsCount,
      accuracy: accuracy,
      errorRate: errorRate,
      isCleanPass: isCleanPass,
      measureStats: measureStats,
      mistakes: _mistakes,
    );
  }

  void _appendMistake(WaitModeSample sample, {required int hesitationMs}) {
    if (maxMistakesPerRun <= 0 || _mistakes.length >= maxMistakesPerRun) {
      return;
    }
    _mistakes.add(_toMistakeEntry(sample, hesitationMs: hesitationMs));
  }

  static WaitModeMistakeLogEntry _toMistakeEntry(
    WaitModeSample sample, {
    required int hesitationMs,
  }) {
    final expected = sample.expectedMidiNotes.toList()..sort();
    final played = sample.playedMidiNotes.toList()..sort();
    return WaitModeMistakeLogEntry(
      measureIndex: sample.measureIndex,
      sliceIndex: sample.sliceIndex,
      clef: sample.clef,
      expectedMidiNotes: expected,
      playedMidiNotes: played,
      hesitationMs: hesitationMs,
      occurredAtMs: sample.timestampMs,
    );
  }
}
