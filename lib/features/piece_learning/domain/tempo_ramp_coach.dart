import 'dart:math' as math;

import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';

export 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_models.dart';

/// Pure-Dart Tempo-Mode weak-bar speed ramp (`70% -> 85% -> 100%`) and 2-fail fallback coach.
abstract final class TempoRampCoach {
  static const List<int> speedRampPercents = <int>[70, 85, 100];
  static const int maxConsecutiveFailures = 2;
  static const double passHitThreshold = TempoLoopSummary.passHitThreshold;
  static const double passTimingThreshold =
      TempoLoopSummary.passTimingThreshold;

  /// Maps numeric catalog difficulty tier (`1..5`) to default [TimingTolerancePreset].
  static TimingTolerancePreset defaultToleranceForTier(int difficultyTier) {
    if (difficultyTier <= 2) {
      return TimingTolerancePreset.relaxed;
    }
    if (difficultyTier == 3) {
      return TimingTolerancePreset.standard;
    }
    return TimingTolerancePreset.strict;
  }

  /// Evaluates a Tempo-Mode loop and recommends ramp speed, section advance, or Wait-Mode fallback.
  static CoachEvaluationResult evaluateRun({
    required String planId,
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
    required SectionMasteryRecord? existingMastery,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
    required List<LearningStage> allStages,
    required int consecutiveFailures,
    required int nowMs,
  }) {
    final updatedMastery = _buildUpdatedMastery(
      planId: planId,
      activeStage: activeStage,
      activeSection: activeSection,
      summary: summary,
      existingMastery: existingMastery,
      nowMs: nowMs,
    );
    final rankedWeaknesses = _rankWeakSections(
      activeStage: activeStage,
      activeSection: activeSection,
      summary: summary,
    );
    final bridgeSummary = _buildBridgeSummary(summary);

    if (!summary.isCleanTempoPass) {
      return _buildFailedLoopResult(
        activeStage: activeStage,
        activeSection: activeSection,
        summary: summary,
        bridgeSummary: bridgeSummary,
        updatedMastery: updatedMastery,
        rankedWeaknesses: rankedWeaknesses,
        nextFailures: consecutiveFailures + 1,
      );
    }

    if (summary.speedPercent < 85) {
      return _buildStepUpResult(
        activeStage: activeStage,
        activeSection: activeSection,
        summary: summary,
        bridgeSummary: bridgeSummary,
        updatedMastery: updatedMastery,
        rankedWeaknesses: rankedWeaknesses,
        nextSpeed: 85,
      );
    }
    if (summary.speedPercent < 100) {
      return _buildStepUpResult(
        activeStage: activeStage,
        activeSection: activeSection,
        summary: summary,
        bridgeSummary: bridgeSummary,
        updatedMastery: updatedMastery,
        rankedWeaknesses: rankedWeaknesses,
        nextSpeed: 100,
      );
    }

    return _buildFullSpeedMasteredResult(
      activeStage: activeStage,
      activeSection: activeSection,
      summary: summary,
      bridgeSummary: bridgeSummary,
      updatedMastery: updatedMastery,
      stageMasteryBySectionKey: stageMasteryBySectionKey,
      allStages: allStages,
      rankedWeaknesses: rankedWeaknesses,
    );
  }

  static WaitModeRunSummary _buildBridgeSummary(TempoLoopSummary summary) {
    final matched = summary.onTimeCount + summary.offBeatCount;
    return WaitModeRunSummary(
      expectedSliceCount: summary.totalTargets,
      matchedSliceCount: matched,
      wrongNotesCount: summary.wrongNotesCount,
      stallsCount: summary.missedCount,
      accuracy: summary.timingAccuracy,
      errorRate: 1.0 - summary.hitAccuracy,
      isCleanPass: summary.isCleanTempoPass,
      measureStats: const <int, MeasureTelemetryStats>{},
      mistakes: const <WaitModeMistakeLogEntry>[],
    );
  }

  static SectionMasteryRecord _buildUpdatedMastery({
    required String planId,
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
    required SectionMasteryRecord? existingMastery,
    required int nowMs,
  }) {
    final passed = summary.isCleanTempoPass;
    final prevSpeed = existingMastery?.bestTempoSpeedPercent;
    final nextSpeed = !passed
        ? prevSpeed
        : (prevSpeed == null
              ? summary.speedPercent
              : math.max(prevSpeed, summary.speedPercent));
    final prevTiming = existingMastery?.bestTimingAccuracy;
    final nextTiming = prevTiming == null
        ? summary.timingAccuracy
        : math.max(prevTiming, summary.timingAccuracy);
    return SectionMasteryRecord(
      planId: planId,
      variantId: activeStage.variantId,
      stageKey: activeStage.stageKey,
      sectionKey: activeSection.sectionKey,
      startMeasureIndex: activeSection.startMeasureIndex,
      endMeasureIndex: activeSection.endMeasureIndex,
      cleanPassStreak: existingMastery?.cleanPassStreak ?? 0,
      isMastered: existingMastery?.isMastered ?? false,
      bestAccuracy: math.max<double>(
        existingMastery?.bestAccuracy ?? 0.0,
        summary.hitAccuracy,
      ),
      bestStallCount: existingMastery?.bestStallCount,
      attemptsCount: (existingMastery?.attemptsCount ?? 0) + 1,
      bestTempoSpeedPercent: nextSpeed,
      bestTimingAccuracy: nextTiming,
      updatedAtMs: nowMs,
    );
  }

  static CoachEvaluationResult _buildFailedLoopResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
    required WaitModeRunSummary bridgeSummary,
    required SectionMasteryRecord updatedMastery,
    required List<RankedSectionWeakness> rankedWeaknesses,
    required int nextFailures,
  }) {
    final focusSection = rankedWeaknesses.isNotEmpty
        ? rankedWeaknesses.first.section
        : activeSection;
    final offerFallback = nextFailures >= maxConsecutiveFailures;
    final pct = (summary.timingAccuracy * 100).round();
    final details = TempoCoachDetails(
      tempoActionKind: offerFallback
          ? TempoCoachActionKind.offerWaitModeFallback
          : TempoCoachActionKind.rampWeakSection,
      summary: summary,
      currentSpeedPercent: summary.speedPercent,
      nextSpeedPercent: 70,
      consecutiveFailures: nextFailures,
      tempoMastered: updatedMastery.isTempoMastered,
      offerWaitModeFallback: offerFallback,
    );
    return CoachEvaluationResult(
      actionKind: CoachActionKind.practiceWeakSection,
      headline: offerFallback
          ? 'Switch to Wait Mode for ${focusSection.barRangeLabel}'
          : 'Slow Down to 70%',
      message: offerFallback
          ? '$nextFailures consecutive Tempo loops missed target ($pct%). '
                'Fall back to Wait Mode to lock in the notes, or loop at 70%.'
          : '$pct% timing accuracy. Loop ${focusSection.barRangeLabel} at 70% '
                'and ramp 70% \u2192 85% \u2192 100%.',
      primaryActionLabel: 'Loop ${focusSection.barRangeLabel} at 70%',
      summary: bridgeSummary,
      updatedMastery: updatedMastery,
      sectionJustMastered: false,
      stageCompleted: false,
      targetStage: activeStage,
      targetSection: focusSection,
      rankedWeaknesses: rankedWeaknesses,
      tempoDetails: details,
    );
  }

  static CoachEvaluationResult _buildStepUpResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
    required WaitModeRunSummary bridgeSummary,
    required SectionMasteryRecord updatedMastery,
    required List<RankedSectionWeakness> rankedWeaknesses,
    required int nextSpeed,
  }) {
    final pct = (summary.timingAccuracy * 100).round();
    final details = TempoCoachDetails(
      tempoActionKind: TempoCoachActionKind.rampStepUp,
      summary: summary,
      currentSpeedPercent: summary.speedPercent,
      nextSpeedPercent: nextSpeed,
      consecutiveFailures: 0,
      tempoMastered: updatedMastery.isTempoMastered,
      offerWaitModeFallback: false,
    );
    return CoachEvaluationResult(
      actionKind: CoachActionKind.repeatForMastery,
      headline: '${summary.speedPercent}% Clean \u2014 Step Up to $nextSpeed%',
      message:
          '$pct% timing accuracy on ${activeSection.barRangeLabel}. '
          'Next rung: $nextSpeed% speed.',
      primaryActionLabel: 'Play at $nextSpeed%',
      summary: bridgeSummary,
      updatedMastery: updatedMastery,
      sectionJustMastered: false,
      stageCompleted: false,
      targetStage: activeStage,
      targetSection: activeSection,
      rankedWeaknesses: rankedWeaknesses,
      tempoDetails: details,
    );
  }

  static CoachEvaluationResult _buildFullSpeedMasteredResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
    required WaitModeRunSummary bridgeSummary,
    required SectionMasteryRecord updatedMastery,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
    required List<LearningStage> allStages,
    required List<RankedSectionWeakness> rankedWeaknesses,
  }) {
    final nextSection = _nextTempoSection(
      activeStage: activeStage,
      activeSection: activeSection,
      updatedMastery: updatedMastery,
      stageMasteryBySectionKey: stageMasteryBySectionKey,
    );
    if (nextSection == null) {
      return _buildStageAdvanceOrComplete(
        activeStage: activeStage,
        activeSection: activeSection,
        summary: summary,
        bridgeSummary: bridgeSummary,
        updatedMastery: updatedMastery,
        allStages: allStages,
        rankedWeaknesses: rankedWeaknesses,
      );
    }
    return CoachEvaluationResult(
      actionKind: CoachActionKind.advanceToNextSection,
      headline: '${activeSection.label} Tempo Mastered!',
      message: '100% speed cleared. Next up: ${nextSection.label}.',
      primaryActionLabel: 'Next: ${nextSection.label}',
      summary: bridgeSummary,
      updatedMastery: updatedMastery,
      sectionJustMastered: true,
      stageCompleted: false,
      targetStage: activeStage,
      targetSection: nextSection,
      rankedWeaknesses: rankedWeaknesses,
      tempoDetails: _masteredTempoDetails(
        TempoCoachActionKind.advanceToNextSection,
        summary,
      ),
    );
  }

  static CoachEvaluationResult _buildStageAdvanceOrComplete({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
    required WaitModeRunSummary bridgeSummary,
    required SectionMasteryRecord updatedMastery,
    required List<LearningStage> allStages,
    required List<RankedSectionWeakness> rankedWeaknesses,
  }) {
    final nextStageIdx = activeStage.orderIndex + 1;
    final nextStage = (nextStageIdx >= 0 && nextStageIdx < allStages.length)
        ? allStages[nextStageIdx]
        : null;
    if (nextStage != null) {
      return CoachEvaluationResult(
        actionKind: CoachActionKind.advanceToNextStage,
        headline: 'Stage Tempo Mastered!',
        message:
            '${activeStage.title} cleared at 100%. Next up: ${nextStage.title}.',
        primaryActionLabel: 'Next Stage',
        summary: bridgeSummary,
        updatedMastery: updatedMastery,
        sectionJustMastered: true,
        stageCompleted: true,
        targetStage: nextStage,
        targetSection: nextStage.sections.first,
        rankedWeaknesses: rankedWeaknesses,
        tempoDetails: _masteredTempoDetails(
          TempoCoachActionKind.advanceToNextStage,
          summary,
        ),
      );
    }
    return CoachEvaluationResult(
      actionKind: CoachActionKind.pieceCompleted,
      headline: 'Piece Tempo Mastered!',
      message: 'Every stage and section cleared at 100% tempo.',
      primaryActionLabel: 'Done',
      summary: bridgeSummary,
      updatedMastery: updatedMastery,
      sectionJustMastered: true,
      stageCompleted: true,
      targetStage: activeStage,
      targetSection: activeSection,
      rankedWeaknesses: rankedWeaknesses,
      tempoDetails: _masteredTempoDetails(
        TempoCoachActionKind.pieceCompleted,
        summary,
      ),
    );
  }

  static TempoCoachDetails _masteredTempoDetails(
    TempoCoachActionKind kind,
    TempoLoopSummary summary,
  ) => TempoCoachDetails(
    tempoActionKind: kind,
    summary: summary,
    currentSpeedPercent: 100,
    nextSpeedPercent: 100,
    consecutiveFailures: 0,
    tempoMastered: true,
    offerWaitModeFallback: false,
  );

  static LearningSection? _nextTempoSection({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required SectionMasteryRecord updatedMastery,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
  }) {
    bool isDone(LearningSection section) =>
        section.sectionKey == updatedMastery.sectionKey
        ? updatedMastery.isTempoMastered
        : (stageMasteryBySectionKey[section.sectionKey]?.isTempoMastered ??
              false);

    final sections = activeStage.sections;
    final activePos = sections.indexWhere(
      (s) => s.sectionKey == activeSection.sectionKey,
    );
    if (activePos >= 0) {
      for (var i = activePos + 1; i < sections.length; i += 1) {
        if (!isDone(sections[i])) {
          return sections[i];
        }
      }
      for (var i = 0; i < activePos; i += 1) {
        if (!isDone(sections[i])) {
          return sections[i];
        }
      }
      return null;
    }
    for (final candidate in sections) {
      if (!isDone(candidate)) {
        return candidate;
      }
    }
    return null;
  }

  static List<RankedSectionWeakness> _rankWeakSections({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required TempoLoopSummary summary,
  }) {
    final candidates = <LearningSection>[
      for (final section in activeStage.sections)
        if (section.kind == LearningSectionKind.phrase &&
            section.startMeasureIndex >= activeSection.startMeasureIndex &&
            section.endMeasureIndex <= activeSection.endMeasureIndex)
          section,
    ];
    final pool = candidates.isEmpty
        ? <LearningSection>[activeSection]
        : candidates;
    final ranked = <RankedSectionWeakness>[];
    for (final section in pool) {
      var wrongs = 0;
      var misses = 0;
      var score = 0.0;
      for (
        var m = section.startMeasureIndex;
        m <= section.endMeasureIndex;
        m += 1
      ) {
        final stats = summary.measureStats[m];
        if (stats != null) {
          wrongs += stats.wrongCount;
          misses += stats.missedCount;
          score += stats.weaknessScore;
        }
      }
      if (score > 0 || wrongs > 0 || misses > 0) {
        ranked.add(
          RankedSectionWeakness(
            section: section,
            wrongCount: wrongs,
            stallCount: misses,
            score: score,
          ),
        );
      }
    }
    ranked.sort((a, b) {
      final scoreCmp = b.score.compareTo(a.score);
      if (scoreCmp != 0) {
        return scoreCmp;
      }
      return a.section.index.compareTo(b.section.index);
    });
    return ranked;
  }
}
