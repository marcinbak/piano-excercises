/// Timing grading outcome for one slice onset in Tempo-Mode practice.
enum TimingHitGrade { onTime, offBeat, missed }

/// Flexible onset timing windows for Tempo-Mode evaluation (`docs/specs/piece-learning.md`).
enum TimingTolerance {
  relaxed(label: 'Relaxed', onTimeWindowMs: 180, offBeatWindowMs: 320),
  standard(label: 'Standard', onTimeWindowMs: 110, offBeatWindowMs: 200),
  strict(label: 'Strict', onTimeWindowMs: 60, offBeatWindowMs: 120);

  const TimingTolerance({
    required this.label,
    required this.onTimeWindowMs,
    required this.offBeatWindowMs,
  });

  final String label;
  final int onTimeWindowMs;
  final int offBeatWindowMs;

  /// Maps numeric catalog difficulty tier (`1..5`) to its default timing tolerance.
  static TimingTolerance defaultForDifficultyTier(int difficultyTier) {
    if (difficultyTier <= 2) {
      return TimingTolerance.relaxed;
    }
    if (difficultyTier == 3) {
      return TimingTolerance.standard;
    }
    return TimingTolerance.strict;
  }

  /// Classifies a signed onset [offsetMs] (`playedMs - expectedMs`).
  TimingHitGrade gradeOffsetMs(int offsetMs) {
    final absOffset = offsetMs.abs();
    if (absOffset <= onTimeWindowMs) {
      return TimingHitGrade.onTime;
    }
    if (absOffset <= offBeatWindowMs) {
      return TimingHitGrade.offBeat;
    }
    return TimingHitGrade.missed;
  }

  /// Whether [offsetMs] falls within `[ -offBeatWindowMs, +offBeatWindowMs ]`.
  bool isWithinWindow(int offsetMs) => offsetMs.abs() <= offBeatWindowMs;
}
