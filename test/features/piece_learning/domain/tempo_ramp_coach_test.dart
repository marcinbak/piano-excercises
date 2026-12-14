import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_coach.dart';

LearningSection _section(int index, int startMeasure, int endMeasure) {
  return LearningSection(
    sectionKey: 'sec_$index',
    index: index,
    startMeasureIndex: startMeasure,
    endMeasureIndex: endMeasure,
    startMeasureNumber: startMeasure + 1,
    endMeasureNumber: endMeasure + 1,
    kind: LearningSectionKind.phrase,
    label: 'Section ${index + 1}',
  );
}

LearningStage _stage({
  required String key,
  required int orderIndex,
  required List<LearningSection> sections,
}) {
  return LearningStage(
    stageKey: key,
    orderIndex: orderIndex,
    variantId: 'v1',
    variantTier: 3,
    variantLabel: 'Intermediate',
    keyMode: LearningKeyMode.original,
    voiceMode: LearningVoiceMode.full,
    handScope: LearningHandScope.both,
    title: 'Stage ${orderIndex + 1}',
    subtitle: 'Full Score',
    sections: sections,
  );
}

SectionMasteryRecord _mastery(
  LearningStage stage,
  LearningSection section, {
  int cleanPassStreak = 2,
  bool isMastered = true,
  double bestAccuracy = 0.96,
  int? bestTempoSpeedPercent,
  double? bestTimingAccuracy,
}) {
  return SectionMasteryRecord(
    planId: 'plan_1',
    variantId: stage.variantId,
    stageKey: stage.stageKey,
    sectionKey: section.sectionKey,
    startMeasureIndex: section.startMeasureIndex,
    endMeasureIndex: section.endMeasureIndex,
    cleanPassStreak: cleanPassStreak,
    isMastered: isMastered,
    bestAccuracy: bestAccuracy,
    attemptsCount: 2,
    bestTempoSpeedPercent: bestTempoSpeedPercent,
    bestTimingAccuracy: bestTimingAccuracy,
    updatedAtMs: 1000,
  );
}

void main() {
  group('TempoRampCoach', () {
    test('maps difficulty tier to default TimingTolerancePreset', () {
      expect(
        TempoRampCoach.defaultToleranceForTier(1),
        TimingTolerancePreset.relaxed,
      );
      expect(
        TempoRampCoach.defaultToleranceForTier(2),
        TimingTolerancePreset.relaxed,
      );
      expect(
        TempoRampCoach.defaultToleranceForTier(3),
        TimingTolerancePreset.standard,
      );
      expect(
        TempoRampCoach.defaultToleranceForTier(4),
        TimingTolerancePreset.strict,
      );
      expect(
        TempoRampCoach.defaultToleranceForTier(5),
        TimingTolerancePreset.strict,
      );
    });

    test(
      'calculates hitAccuracy, timingAccuracy, and clean-pass thresholds',
      () {
        final clean = TempoLoopSummary(
          speedPercent: 85,
          tolerance: TimingTolerancePreset.standard,
          totalTargets: 10,
          onTimeCount: 7,
          offBeatCount: 2, // timing = (7 + 1) / 10 = 0.80, hit = 9/10 = 0.90
          missedCount: 1,
          wrongNotesCount: 0,
        );
        expect(clean.hitAccuracy, closeTo(0.90, 1e-6));
        expect(clean.timingAccuracy, closeTo(0.80, 1e-6));
        expect(clean.isCleanTempoPass, isTrue);

        final tooManyOffBeats = TempoLoopSummary(
          speedPercent: 85,
          tolerance: TimingTolerancePreset.standard,
          totalTargets: 10,
          onTimeCount: 5,
          offBeatCount: 5, // hit = 1.0, timing = (5 + 2.5)/10 = 0.75 < 0.80
          missedCount: 0,
          wrongNotesCount: 0,
        );
        expect(tooManyOffBeats.isCleanTempoPass, isFalse);
      },
    );

    test('first failed Tempo loop targets weakest bar at 70%; second consecutive failure offers Wait-Mode fallback while preserving Wait mastery', () {
      final s0 = _section(0, 0, 3);
      final s1 = _section(1, 4, 7);
      const stitch = LearningSection(
        sectionKey: 'stitch_0_1',
        index: 2,
        startMeasureIndex: 0,
        endMeasureIndex: 7,
        startMeasureNumber: 1,
        endMeasureNumber: 8,
        kind: LearningSectionKind.stitch,
        label: 'Bars 1\u20138',
      );
      final stage = _stage(
        key: 'stage_full',
        orderIndex: 0,
        sections: <LearningSection>[s0, s1, stitch],
      );
      final existingWaitMastery = _mastery(
        stage,
        stitch,
        cleanPassStreak: 2,
        isMastered: true,
        bestTempoSpeedPercent: 85,
        bestTimingAccuracy: 0.90,
      );

      final failSummary = TempoLoopSummary(
        speedPercent: 100,
        tolerance: TimingTolerancePreset.standard,
        totalTargets: 8,
        onTimeCount: 3,
        offBeatCount: 1,
        missedCount: 4,
        wrongNotesCount: 2,
        measureStats: <int, TempoLoopMeasureStats>{
          0: const TempoLoopMeasureStats(
            measureIndex: 0,
            onTimeCount: 3,
            offBeatCount: 1,
            missedCount: 0,
            wrongCount: 0,
          ),
          5: const TempoLoopMeasureStats(
            measureIndex: 5,
            onTimeCount: 0,
            offBeatCount: 0,
            missedCount: 4,
            wrongCount: 2,
          ),
        },
      );

      final firstFail = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage,
        activeSection: stitch,
        summary: failSummary,
        existingMastery: existingWaitMastery,
        stageMasteryBySectionKey: <String, SectionMasteryRecord>{
          stitch.sectionKey: existingWaitMastery,
        },
        allStages: <LearningStage>[stage],
        consecutiveFailures: 0,
        nowMs: 2000,
      );
      expect(firstFail.targetSection.sectionKey, s1.sectionKey);
      expect(
        firstFail.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.rampWeakSection,
      );
      expect(firstFail.tempoDetails?.nextSpeedPercent, 70);
      expect(firstFail.tempoDetails?.consecutiveFailures, 1);
      expect(firstFail.tempoDetails?.offerWaitModeFallback, isFalse);
      // Never regresses Wait-Mode mastery or prior best speed/timing.
      expect(firstFail.updatedMastery.isMastered, isTrue);
      expect(firstFail.updatedMastery.cleanPassStreak, 2);
      expect(firstFail.updatedMastery.bestTempoSpeedPercent, 85);
      expect(firstFail.updatedMastery.bestTimingAccuracy, 0.90);

      final secondFail = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage,
        activeSection: s1,
        summary: failSummary,
        existingMastery: firstFail.updatedMastery,
        stageMasteryBySectionKey: <String, SectionMasteryRecord>{
          s0.sectionKey: firstFail.updatedMastery,
        },
        allStages: <LearningStage>[stage],
        consecutiveFailures: 1,
        nowMs: 3000,
      );
      expect(
        secondFail.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.offerWaitModeFallback,
      );
      expect(secondFail.tempoDetails?.consecutiveFailures, 2);
      expect(secondFail.tempoDetails?.offerWaitModeFallback, isTrue);
      expect(secondFail.tempoDetails?.nextSpeedPercent, 70);
    });

    test('ramps cleanly 70% -> 85% -> 100% and advances section, stage, then pieceCompleted', () {
      final s0 = _section(0, 0, 3);
      final s1 = _section(1, 4, 7);
      final stage0 = _stage(
        key: 'stage_0',
        orderIndex: 0,
        sections: <LearningSection>[s0, s1],
      );
      final s2 = _section(0, 0, 7);
      final stage1 = _stage(
        key: 'stage_1',
        orderIndex: 1,
        sections: <LearningSection>[s2],
      );
      final allStages = <LearningStage>[stage0, stage1];

      TempoLoopSummary cleanAt(int speed) => TempoLoopSummary(
        speedPercent: speed,
        tolerance: TimingTolerancePreset.standard,
        totalTargets: 4,
        onTimeCount: 4,
        offBeatCount: 0,
        missedCount: 0,
        wrongNotesCount: 0,
      );

      final pass70 = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage0,
        activeSection: s0,
        summary: cleanAt(70),
        existingMastery: null,
        stageMasteryBySectionKey: const <String, SectionMasteryRecord>{},
        allStages: allStages,
        consecutiveFailures: 1,
        nowMs: 100,
      );
      expect(
        pass70.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.rampStepUp,
      );
      expect(pass70.tempoDetails?.nextSpeedPercent, 85);
      expect(pass70.tempoDetails?.consecutiveFailures, 0);
      expect(pass70.updatedMastery.bestTempoSpeedPercent, 70);
      expect(pass70.updatedMastery.isTempoMastered, isFalse);

      final pass85 = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage0,
        activeSection: s0,
        summary: cleanAt(85),
        existingMastery: pass70.updatedMastery,
        stageMasteryBySectionKey: <String, SectionMasteryRecord>{
          s0.sectionKey: pass70.updatedMastery,
        },
        allStages: allStages,
        consecutiveFailures: 0,
        nowMs: 200,
      );
      expect(
        pass85.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.rampStepUp,
      );
      expect(pass85.tempoDetails?.nextSpeedPercent, 100);
      expect(pass85.updatedMastery.bestTempoSpeedPercent, 85);
      expect(pass85.updatedMastery.isTempoMastered, isFalse);

      final pass100s0 = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage0,
        activeSection: s0,
        summary: cleanAt(100),
        existingMastery: pass85.updatedMastery,
        stageMasteryBySectionKey: <String, SectionMasteryRecord>{
          s0.sectionKey: pass85.updatedMastery,
        },
        allStages: allStages,
        consecutiveFailures: 0,
        nowMs: 300,
      );
      expect(
        pass100s0.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.advanceToNextSection,
      );
      expect(pass100s0.actionKind, CoachActionKind.advanceToNextSection);
      expect(pass100s0.targetSection.sectionKey, s1.sectionKey);
      expect(pass100s0.updatedMastery.isTempoMastered, isTrue);

      final pass100s1 = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage0,
        activeSection: s1,
        summary: cleanAt(100),
        existingMastery: null,
        stageMasteryBySectionKey: <String, SectionMasteryRecord>{
          s0.sectionKey: pass100s0.updatedMastery,
        },
        allStages: allStages,
        consecutiveFailures: 0,
        nowMs: 400,
      );
      expect(
        pass100s1.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.advanceToNextStage,
      );
      expect(pass100s1.targetStage.stageKey, stage1.stageKey);
      expect(pass100s1.targetSection.sectionKey, s2.sectionKey);

      final pass100Final = TempoRampCoach.evaluateRun(
        planId: 'plan_1',
        activeStage: stage1,
        activeSection: s2,
        summary: cleanAt(100),
        existingMastery: null,
        stageMasteryBySectionKey: const <String, SectionMasteryRecord>{},
        allStages: allStages,
        consecutiveFailures: 0,
        nowMs: 500,
      );
      expect(
        pass100Final.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.pieceCompleted,
      );
      expect(pass100Final.actionKind, CoachActionKind.pieceCompleted);
    });
  });
}
