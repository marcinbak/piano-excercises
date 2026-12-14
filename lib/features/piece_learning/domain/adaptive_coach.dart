import 'dart:math' as math;

import 'package:piano_exercises/features/piece_learning/domain/learning_coach_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';
import 'package:piano_exercises/shared/music/music.dart';

export 'package:piano_exercises/features/piece_learning/domain/learning_coach_models.dart';

/// Pure-Dart adaptive coaching state machine for Wait-Mode sectional mastery.
abstract final class AdaptiveCoach {
  static const int requiredCleanPasses = 2;
  static const double singleHandErrorThreshold = 0.30;

  /// Evaluates [summary] and produces monotonic mastery updates + next coaching action.
  static CoachEvaluationResult evaluateRun({
    required String planId,
    required LearningStage activeStage,
    required LearningSection activeSection,
    required LearningHandScope currentHandScope,
    required WaitModeRunSummary summary,
    required SectionMasteryRecord? existingMastery,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
    required List<LearningStage> allStages,
    required int nowMs,
  }) {
    final masteryOutcome = _buildUpdatedMastery(
      planId: planId,
      activeStage: activeStage,
      activeSection: activeSection,
      summary: summary,
      existingMastery: existingMastery,
      nowMs: nowMs,
    );
    final updatedMastery = masteryOutcome.mastery;
    final rankedWeaknesses = _rankWeakSections(
      activeStage: activeStage,
      activeSection: activeSection,
      summary: summary,
    );
    final stageCompleted = _isStageMastered(
      activeStage: activeStage,
      updatedMastery: updatedMastery,
      stageMasteryBySectionKey: stageMasteryBySectionKey,
    );

    if (!summary.isCleanPass) {
      return _buildWeakSectionResult(
        activeStage: activeStage,
        activeSection: activeSection,
        currentHandScope: currentHandScope,
        summary: summary,
        updatedMastery: updatedMastery,
        stageCompleted: stageCompleted,
        rankedWeaknesses: rankedWeaknesses,
      );
    }

    if (!updatedMastery.isMastered) {
      return _buildRepeatPassResult(
        activeStage: activeStage,
        activeSection: activeSection,
        summary: summary,
        updatedMastery: updatedMastery,
        rankedWeaknesses: rankedWeaknesses,
      );
    }

    if (stageCompleted) {
      return _buildMasteredStageResult(
        activeStage: activeStage,
        activeSection: activeSection,
        summary: summary,
        updatedMastery: updatedMastery,
        sectionJustMastered: masteryOutcome.sectionJustMastered,
        allStages: allStages,
        rankedWeaknesses: rankedWeaknesses,
      );
    }

    return _buildAdvanceSectionResult(
      activeStage: activeStage,
      activeSection: activeSection,
      summary: summary,
      updatedMastery: updatedMastery,
      sectionJustMastered: masteryOutcome.sectionJustMastered,
      stageMasteryBySectionKey: stageMasteryBySectionKey,
      rankedWeaknesses: rankedWeaknesses,
    );
  }

  static CoachEvaluationResult _buildRepeatPassResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required WaitModeRunSummary summary,
    required SectionMasteryRecord updatedMastery,
    required List<RankedSectionWeakness> rankedWeaknesses,
  }) {
    return CoachEvaluationResult(
      actionKind: CoachActionKind.repeatForMastery,
      headline: 'Pass 1 of $requiredCleanPasses Clean',
      message:
          'Play ${activeSection.barRangeLabel} cleanly once more to lock in mastery.',
      primaryActionLabel: 'Play Pass 2',
      summary: summary,
      updatedMastery: updatedMastery,
      sectionJustMastered: false,
      stageCompleted: false,
      targetStage: activeStage,
      targetSection: activeSection,
      rankedWeaknesses: rankedWeaknesses,
    );
  }

  static CoachEvaluationResult _buildAdvanceSectionResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required WaitModeRunSummary summary,
    required SectionMasteryRecord updatedMastery,
    required bool sectionJustMastered,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
    required List<RankedSectionWeakness> rankedWeaknesses,
  }) {
    final nextSection = _nextUnmasteredSection(
      activeStage: activeStage,
      activeSection: activeSection,
      updatedMastery: updatedMastery,
      stageMasteryBySectionKey: stageMasteryBySectionKey,
    );
    return CoachEvaluationResult(
      actionKind: CoachActionKind.advanceToNextSection,
      headline: '${activeSection.label} Mastered!',
      message: 'Ready to move on to ${nextSection.label}.',
      primaryActionLabel: 'Next: ${nextSection.label}',
      summary: summary,
      updatedMastery: updatedMastery,
      sectionJustMastered: sectionJustMastered,
      stageCompleted: false,
      targetStage: activeStage,
      targetSection: nextSection,
      rankedWeaknesses: rankedWeaknesses,
    );
  }

  static ({SectionMasteryRecord mastery, bool sectionJustMastered})
  _buildUpdatedMastery({
    required String planId,
    required LearningStage activeStage,
    required LearningSection activeSection,
    required WaitModeRunSummary summary,
    required SectionMasteryRecord? existingMastery,
    required int nowMs,
  }) {
    final previousStreak = existingMastery?.cleanPassStreak ?? 0;
    final wasMastered = existingMastery?.isMastered ?? false;
    final nextStreak = summary.isCleanPass
        ? math.min<int>(requiredCleanPasses, previousStreak + 1)
        : 0;
    final nextMastered =
        wasMastered ||
        (summary.isCleanPass && nextStreak >= requiredCleanPasses);
    final completedFullRun =
        summary.expectedSliceCount > 0 &&
        summary.matchedSliceCount >= summary.expectedSliceCount;
    final prevBestStalls = existingMastery?.bestStallCount;
    final bestStallCount = !completedFullRun
        ? prevBestStalls
        : (prevBestStalls == null
              ? summary.stallsCount
              : math.min<int>(prevBestStalls, summary.stallsCount));
    final mastery = SectionMasteryRecord(
      planId: planId,
      variantId: activeStage.variantId,
      stageKey: activeStage.stageKey,
      sectionKey: activeSection.sectionKey,
      startMeasureIndex: activeSection.startMeasureIndex,
      endMeasureIndex: activeSection.endMeasureIndex,
      cleanPassStreak: nextMastered ? requiredCleanPasses : nextStreak,
      isMastered: nextMastered,
      bestAccuracy: math.max<double>(
        existingMastery?.bestAccuracy ?? 0.0,
        summary.accuracy,
      ),
      bestStallCount: bestStallCount,
      attemptsCount: (existingMastery?.attemptsCount ?? 0) + 1,
      bestTempoSpeedPercent: existingMastery?.bestTempoSpeedPercent,
      bestTimingAccuracy: existingMastery?.bestTimingAccuracy,
      updatedAtMs: nowMs,
    );
    return (
      mastery: mastery,
      sectionJustMastered: !wasMastered && nextMastered,
    );
  }

  static CoachEvaluationResult _buildWeakSectionResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required LearningHandScope currentHandScope,
    required WaitModeRunSummary summary,
    required SectionMasteryRecord updatedMastery,
    required bool stageCompleted,
    required List<RankedSectionWeakness> rankedWeaknesses,
  }) {
    final suggestedHand = _suggestHandScope(
      summary: summary,
      currentHandScope: currentHandScope,
    );
    final focusSection = rankedWeaknesses.isNotEmpty
        ? rankedWeaknesses.first.section
        : activeSection;
    final pct = (summary.accuracy * 100).round();
    final handNote = suggestedHand == null
        ? ''
        : ' Try ${suggestedHand.label} isolation to steady the notes.';
    return CoachEvaluationResult(
      actionKind: CoachActionKind.practiceWeakSection,
      headline: 'Practice ${focusSection.barRangeLabel}',
      message:
          '$pct% accuracy with ${summary.stallsCount} hesitation(s). '
          'Loop ${focusSection.barRangeLabel} for $requiredCleanPasses clean passes.$handNote',
      primaryActionLabel: 'Practice ${focusSection.barRangeLabel}',
      summary: summary,
      updatedMastery: updatedMastery,
      sectionJustMastered: false,
      stageCompleted: stageCompleted,
      targetStage: activeStage,
      targetSection: focusSection,
      suggestedHandScope: suggestedHand,
      rankedWeaknesses: rankedWeaknesses,
    );
  }

  static CoachEvaluationResult _buildMasteredStageResult({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required WaitModeRunSummary summary,
    required SectionMasteryRecord updatedMastery,
    required bool sectionJustMastered,
    required List<LearningStage> allStages,
    required List<RankedSectionWeakness> rankedWeaknesses,
  }) {
    final nextStage = _nextStage(activeStage, allStages);
    if (nextStage != null) {
      return CoachEvaluationResult(
        actionKind: CoachActionKind.advanceToNextStage,
        headline: 'Stage Complete!',
        message: '${activeStage.title} mastered. Next up: ${nextStage.title}.',
        primaryActionLabel: 'Next Stage',
        summary: summary,
        updatedMastery: updatedMastery,
        sectionJustMastered: sectionJustMastered,
        stageCompleted: true,
        targetStage: nextStage,
        targetSection: nextStage.sections.first,
        rankedWeaknesses: rankedWeaknesses,
      );
    }
    return CoachEvaluationResult(
      actionKind: CoachActionKind.pieceCompleted,
      headline: 'All Stages Mastered!',
      message: 'Every stage and section in this piece is mastered.',
      primaryActionLabel: 'Done',
      summary: summary,
      updatedMastery: updatedMastery,
      sectionJustMastered: sectionJustMastered,
      stageCompleted: true,
      targetStage: activeStage,
      targetSection: activeSection,
      rankedWeaknesses: rankedWeaknesses,
    );
  }

  static List<RankedSectionWeakness> _rankWeakSections({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required WaitModeRunSummary summary,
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
      var stalls = 0;
      var score = 0.0;
      for (
        var m = section.startMeasureIndex;
        m <= section.endMeasureIndex;
        m += 1
      ) {
        final stats = summary.measureStats[m];
        if (stats != null) {
          wrongs += stats.wrongCount;
          stalls += stats.stallCount;
          score += stats.weaknessScore;
        }
      }
      if (score > 0 || wrongs > 0 || stalls > 0) {
        ranked.add(
          RankedSectionWeakness(
            section: section,
            wrongCount: wrongs,
            stallCount: stalls,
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

  static bool _isStageMastered({
    required LearningStage activeStage,
    required SectionMasteryRecord updatedMastery,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
  }) {
    for (final section in activeStage.sections) {
      final mastered = section.sectionKey == updatedMastery.sectionKey
          ? updatedMastery.isMastered
          : (stageMasteryBySectionKey[section.sectionKey]?.isMastered ?? false);
      if (!mastered) {
        return false;
      }
    }
    return activeStage.sections.isNotEmpty;
  }

  static LearningSection _nextUnmasteredSection({
    required LearningStage activeStage,
    required LearningSection activeSection,
    required SectionMasteryRecord updatedMastery,
    required Map<String, SectionMasteryRecord> stageMasteryBySectionKey,
  }) {
    bool isDone(LearningSection section) =>
        section.sectionKey == updatedMastery.sectionKey
        ? updatedMastery.isMastered
        : (stageMasteryBySectionKey[section.sectionKey]?.isMastered ?? false);

    final sections = activeStage.sections;
    final activePos = sections.indexWhere(
      (s) => s.sectionKey == activeSection.sectionKey,
    );
    if (activePos < 0) {
      for (final candidate in sections) {
        if (!isDone(candidate)) {
          return candidate;
        }
      }
      return sections.last;
    }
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
    return sections.last;
  }

  static LearningStage? _nextStage(
    LearningStage current,
    List<LearningStage> allStages,
  ) {
    final idx = current.orderIndex + 1;
    if (idx >= 0 && idx < allStages.length) {
      return allStages[idx];
    }
    return null;
  }

  static LearningHandScope? _suggestHandScope({
    required WaitModeRunSummary summary,
    required LearningHandScope currentHandScope,
  }) {
    if (currentHandScope != LearningHandScope.both ||
        summary.errorRate < singleHandErrorThreshold) {
      return null;
    }
    var trebleErrors = 0;
    var bassErrors = 0;
    for (final mistake in summary.mistakes) {
      if (mistake.clef == Clef.bass) {
        bassErrors += 1;
      } else {
        trebleErrors += 1;
      }
    }
    return bassErrors > trebleErrors
        ? LearningHandScope.left
        : LearningHandScope.right;
  }
}
