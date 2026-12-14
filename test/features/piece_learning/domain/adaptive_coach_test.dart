import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';
import 'package:piano_exercises/shared/music/music.dart';

LearningStage _stage({int orderIndex = 0}) {
  const s1 = LearningSection(
    sectionKey: 'p_0_3',
    index: 0,
    startMeasureIndex: 0,
    endMeasureIndex: 3,
    startMeasureNumber: 1,
    endMeasureNumber: 4,
    kind: LearningSectionKind.phrase,
    label: 'Bars 1–4',
  );
  const s2 = LearningSection(
    sectionKey: 'p_4_7',
    index: 1,
    startMeasureIndex: 4,
    endMeasureIndex: 7,
    startMeasureNumber: 5,
    endMeasureNumber: 8,
    kind: LearningSectionKind.phrase,
    label: 'Bars 5–8',
  );
  const stitch = LearningSection(
    sectionKey: 's_0_7',
    index: 2,
    startMeasureIndex: 0,
    endMeasureIndex: 7,
    startMeasureNumber: 1,
    endMeasureNumber: 8,
    kind: LearningSectionKind.stitch,
    label: 'Stitch 1–8',
  );
  return LearningStage(
    stageKey: 'v:v1|k:original|v:full|h:both|#$orderIndex',
    orderIndex: orderIndex,
    variantId: 'v1',
    variantTier: 1,
    variantLabel: 'Original',
    keyMode: LearningKeyMode.original,
    voiceMode: LearningVoiceMode.full,
    handScope: LearningHandScope.both,
    title: 'Stage ${orderIndex + 1}',
    subtitle: 'Original',
    sections: const <LearningSection>[s1, s2, stitch],
  );
}

WaitModeRunSummary _cleanSummary({int slices = 8}) => WaitModeRunSummary(
  expectedSliceCount: slices,
  matchedSliceCount: slices,
  wrongNotesCount: 0,
  stallsCount: 0,
  accuracy: 1.0,
  errorRate: 0.0,
  isCleanPass: true,
  measureStats: const <int, MeasureTelemetryStats>{},
  mistakes: const <WaitModeMistakeLogEntry>[],
);

void main() {
  group('AdaptiveCoach', () {
    test('requires 2 consecutive clean passes to master and advances across stitch progression', () {
      final stage1 = _stage(orderIndex: 0);
      final stage2 = _stage(orderIndex: 1);
      final allStages = <LearningStage>[stage1, stage2];
      final s1 = stage1.sections[0];
      final s2 = stage1.sections[1];
      final stitch = stage1.sections[2];

      // Pass 1 clean on Bars 1-4 -> streak 1, repeatForMastery.
      final pass1 = AdaptiveCoach.evaluateRun(
        planId: 'plan-1',
        activeStage: stage1,
        activeSection: s1,
        currentHandScope: LearningHandScope.both,
        summary: _cleanSummary(),
        existingMastery: null,
        stageMasteryBySectionKey: const {},
        allStages: allStages,
        nowMs: 1000,
      );
      expect(pass1.actionKind, CoachActionKind.repeatForMastery);
      expect(pass1.updatedMastery.cleanPassStreak, 1);
      expect(pass1.updatedMastery.isMastered, isFalse);

      // Pass 2 clean on Bars 1-4 -> mastered, advance to Bars 5-8.
      final pass2 = AdaptiveCoach.evaluateRun(
        planId: 'plan-1',
        activeStage: stage1,
        activeSection: s1,
        currentHandScope: LearningHandScope.both,
        summary: _cleanSummary(),
        existingMastery: pass1.updatedMastery,
        stageMasteryBySectionKey: {s1.sectionKey: pass1.updatedMastery},
        allStages: allStages,
        nowMs: 2000,
      );
      expect(pass2.actionKind, CoachActionKind.advanceToNextSection);
      expect(pass2.sectionJustMastered, isTrue);
      expect(pass2.updatedMastery.isMastered, isTrue);
      expect(pass2.targetSection, s2);

      // After s1 and s2 mastered, stitch mastery completes stage and moves to stage2.
      final masteredS2 = SectionMasteryRecord(
        planId: 'plan-1',
        variantId: 'v1',
        stageKey: stage1.stageKey,
        sectionKey: s2.sectionKey,
        startMeasureIndex: s2.startMeasureIndex,
        endMeasureIndex: s2.endMeasureIndex,
        cleanPassStreak: 2,
        isMastered: true,
        bestAccuracy: 1.0,
        bestStallCount: 0,
        attemptsCount: 2,
        updatedAtMs: 3000,
      );
      final stageMap = <String, SectionMasteryRecord>{
        s1.sectionKey: pass2.updatedMastery,
        s2.sectionKey: masteredS2,
      };
      final stitchPass1 = AdaptiveCoach.evaluateRun(
        planId: 'plan-1',
        activeStage: stage1,
        activeSection: stitch,
        currentHandScope: LearningHandScope.both,
        summary: _cleanSummary(),
        existingMastery: null,
        stageMasteryBySectionKey: stageMap,
        allStages: allStages,
        nowMs: 4000,
      );
      final stitchPass2 = AdaptiveCoach.evaluateRun(
        planId: 'plan-1',
        activeStage: stage1,
        activeSection: stitch,
        currentHandScope: LearningHandScope.both,
        summary: _cleanSummary(),
        existingMastery: stitchPass1.updatedMastery,
        stageMasteryBySectionKey: stageMap,
        allStages: allStages,
        nowMs: 5000,
      );
      expect(stitchPass2.stageCompleted, isTrue);
      expect(stitchPass2.actionKind, CoachActionKind.advanceToNextStage);
      expect(stitchPass2.targetStage, stage2);
      expect(stitchPass2.targetSection, stage2.sections.first);
    });

    test('ranks weakest phrase from failed stitch run and suggests LH isolation at >=30% error rate', () {
      final stage = _stage();
      final stitch = stage.sections[2];
      final summary = WaitModeRunSummary(
        expectedSliceCount: 10,
        matchedSliceCount: 10,
        wrongNotesCount: 5,
        stallsCount: 2,
        accuracy: 10 / 15,
        errorRate: 5 / 15,
        isCleanPass: false,
        measureStats: const <int, MeasureTelemetryStats>{
          1: MeasureTelemetryStats(
            measureIndex: 1,
            wrongCount: 1,
            stallCount: 0,
            totalHesitationMs: 400,
            maxHesitationMs: 400,
          ),
          5: MeasureTelemetryStats(
            measureIndex: 5,
            wrongCount: 4,
            stallCount: 2,
            totalHesitationMs: 4500,
            maxHesitationMs: 2500,
          ),
        },
        mistakes: <WaitModeMistakeLogEntry>[
          for (var i = 0; i < 4; i += 1)
            WaitModeMistakeLogEntry(
              measureIndex: 5,
              sliceIndex: i,
              clef: Clef.bass,
              expectedMidiNotes: const [48],
              playedMidiNotes: const [50],
              hesitationMs: 2000,
              occurredAtMs: 1000 + i,
            ),
          WaitModeMistakeLogEntry(
            measureIndex: 1,
            sliceIndex: 0,
            clef: Clef.treble,
            expectedMidiNotes: const [60],
            playedMidiNotes: const [62],
            hesitationMs: 400,
            occurredAtMs: 1010,
          ),
        ],
      );

      final result = AdaptiveCoach.evaluateRun(
        planId: 'plan-1',
        activeStage: stage,
        activeSection: stitch,
        currentHandScope: LearningHandScope.both,
        summary: summary,
        existingMastery: SectionMasteryRecord(
          planId: 'plan-1',
          variantId: 'v1',
          stageKey: stage.stageKey,
          sectionKey: stitch.sectionKey,
          startMeasureIndex: 0,
          endMeasureIndex: 7,
          cleanPassStreak: 1,
          isMastered: true, // already mastered -> must stay monotonic!
          bestAccuracy: 0.95,
          bestStallCount: 0,
          attemptsCount: 2,
          updatedAtMs: 500,
        ),
        stageMasteryBySectionKey: const {},
        allStages: <LearningStage>[stage],
        nowMs: 2000,
      );

      expect(result.actionKind, CoachActionKind.practiceWeakSection);
      expect(result.targetSection, stage.sections[1]); // Bars 5-8
      expect(result.headline, 'Practice Bars 5–8');
      expect(result.suggestedHandScope, LearningHandScope.left);
      expect(result.updatedMastery.isMastered, isTrue); // monotonic preserved
    });

    test('scans from section 0 when a custom loop section finishes while section 0 is unmastered', () {
      final stage = _stage();
      const customLoop = LearningSection(
        sectionKey: 'c_1_2',
        index: 0,
        startMeasureIndex: 1,
        endMeasureIndex: 2,
        startMeasureNumber: 2,
        endMeasureNumber: 3,
        kind: LearningSectionKind.phrase,
        label: 'Bars 2–3',
      );
      const pass1Mastery = SectionMasteryRecord(
        planId: 'plan-1',
        variantId: 'v1',
        stageKey: 'v:v1|k:original|v:full|h:both|#0',
        sectionKey: 'c_1_2',
        startMeasureIndex: 1,
        endMeasureIndex: 2,
        cleanPassStreak: 1,
        isMastered: false,
        bestAccuracy: 1.0,
        bestStallCount: 0,
        attemptsCount: 1,
        updatedAtMs: 500,
      );

      final result = AdaptiveCoach.evaluateRun(
        planId: 'plan-1',
        activeStage: stage,
        activeSection: customLoop,
        currentHandScope: LearningHandScope.both,
        summary: WaitModeRunSummary(
          expectedSliceCount: 4,
          matchedSliceCount: 4,
          wrongNotesCount: 0,
          stallsCount: 0,
          accuracy: 1.0,
          errorRate: 0.0,
          isCleanPass: true,
          measureStats: const <int, MeasureTelemetryStats>{},
          mistakes: const <WaitModeMistakeLogEntry>[],
        ),
        existingMastery: pass1Mastery,
        stageMasteryBySectionKey: const <String, SectionMasteryRecord>{},
        allStages: <LearningStage>[stage],
        nowMs: 2000,
      );

      expect(result.actionKind, CoachActionKind.advanceToNextSection);
      expect(result.targetSection, stage.sections.first);
    });
  });
}
