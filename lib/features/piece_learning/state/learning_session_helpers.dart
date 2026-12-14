import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/phrase_chunker.dart';
import 'package:piano_exercises/features/piece_learning/domain/stage_ladder_builder.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Memoizes simplified stage [Score] identity across rebuilds for [PracticeSessionKey].
final class LearningScoreCache {
  Score? _rawScore;
  String? _stageKey;
  bool? _whiteKeys;
  Score? _simplified;

  Score resolve(Score rawScore, LearningStage stage, bool whiteKeys) {
    if (identical(_rawScore, rawScore) &&
        _stageKey == stage.stageKey &&
        _whiteKeys == whiteKeys &&
        _simplified != null) {
      return _simplified!;
    }
    final resolved = LearningStageMapper.resolveStageScore(
      rawScore,
      stage,
      whiteKeysOverride: whiteKeys,
    );
    _rawScore = rawScore;
    _stageKey = stage.stageKey;
    _whiteKeys = whiteKeys;
    _simplified = resolved;
    return resolved;
  }
}

/// Resolves the initial/updated stage, section, and clamped plan from a loaded [bundle].
({
  LearningPlanSnapshot snapshot,
  List<LearningStage> stages,
  LearningStage stage,
  LearningSection section,
  Score rawScore,
  LearningHandScope handScope,
  bool whiteKeys,
})
resolveLearningSessionTarget({
  required LearningPieceBundle bundle,
  required LearningPlanSnapshot initialSnapshot,
  required List<LearningStage> stages,
  required LearningSessionState currentState,
}) {
  final plan = initialSnapshot.plan;
  final stage = StageLadderBuilder.reanchorStage(
    previousStageKey: plan.activeStageKey,
    previousVariantId: plan.activeVariantId,
    stages: stages,
  );
  if (stage == null) {
    throw StateError('No learning stages generated.');
  }
  final rawScore = bundle.scoresByVariantId[stage.variantId];
  if (rawScore == null) {
    throw StateError('Missing score for variant ${stage.variantId}.');
  }
  final section =
      PhraseChunker.reanchorSection(
        previousSectionKey: plan.activeSectionKey,
        previousStartMeasure: plan.weakStartMeasureIndex,
        previousEndMeasure: plan.weakEndMeasureIndex,
        sections: stage.sections,
        measureCount: rawScore.measures.length,
      ) ??
      stage.sections.first;
  final whiteKeys =
      currentState.activeStage?.stageKey == stage.stageKey &&
          currentState.activeScore != null
      ? currentState.whiteKeysEnabled
      : (stage.keyMode == LearningKeyMode.naturalKey);
  final handScope = resolveEffectiveHandScope(
    rawScore: rawScore,
    stage: stage,
    preferred: plan.handOverride,
  );
  return (
    snapshot: initialSnapshot,
    stages: stages,
    stage: stage,
    section: section,
    rawScore: rawScore,
    handScope: handScope,
    whiteKeys: whiteKeys,
  );
}

/// Validates [preferred] hand isolation against [stage] and available staff notes.
LearningHandScope resolveEffectiveHandScope({
  required Score rawScore,
  required LearningStage stage,
  LearningHandScope? preferred,
}) {
  if (preferred == null || stage.voiceMode == LearningVoiceMode.melodyOnly) {
    return stage.handScope;
  }
  final hasTreble = rawScore.slices.any(
    (s) => s.requiredTrebleNotes.isNotEmpty,
  );
  final hasBass = rawScore.slices.any((s) => s.requiredBassNotes.isNotEmpty);
  if (preferred == LearningHandScope.right && !hasTreble) {
    return stage.handScope;
  }
  if (preferred == LearningHandScope.left && !hasBass) {
    return stage.handScope;
  }
  return preferred;
}

/// Clamps stored weak-section bounds inside `0 .. measureCount - 1`.
LearningPlan clampWeakSectionInPlan(LearningPlan plan, int measureCount) {
  final start = plan.weakStartMeasureIndex;
  final end = plan.weakEndMeasureIndex;
  if (start == null || end == null) {
    return plan;
  }
  final clamped = PhraseChunker.clampBounds(start, end, measureCount);
  if (clamped == null) {
    return plan.copyWith(clearWeakSection: true);
  }
  if (clamped.$1 == start && clamped.$2 == end) {
    return plan;
  }
  return plan.copyWith(
    weakStartMeasureIndex: clamped.$1,
    weakEndMeasureIndex: clamped.$2,
  );
}

/// Builds a custom [LearningSection] clamped to [score] measure bounds.
LearningSection? buildCustomLearningSection({
  required LearningStage stage,
  required Score score,
  required int startMeasureIndex,
  required int endMeasureIndex,
}) {
  final clamped = PhraseChunker.clampBounds(
    startMeasureIndex,
    endMeasureIndex,
    score.measures.length,
  );
  if (clamped == null) {
    return null;
  }
  for (final candidate in stage.sections) {
    if (candidate.startMeasureIndex == clamped.$1 &&
        candidate.endMeasureIndex == clamped.$2) {
      return candidate;
    }
  }
  final startNum = score.measures[clamped.$1].measureNumber > 0
      ? score.measures[clamped.$1].measureNumber
      : clamped.$1 + 1;
  final endNum = score.measures[clamped.$2].measureNumber > 0
      ? score.measures[clamped.$2].measureNumber
      : clamped.$2 + 1;
  return LearningSection(
    sectionKey: 'c_${clamped.$1}_${clamped.$2}',
    index: 0,
    startMeasureIndex: clamped.$1,
    endMeasureIndex: clamped.$2,
    startMeasureNumber: startNum,
    endMeasureNumber: endNum,
    kind: LearningSectionKind.phrase,
    label: startNum == endNum ? 'Bar $startNum' : 'Bars $startNum\u2013$endNum',
  );
}

/// Evaluates a completed Wait-Mode pass and persists mastery, mistakes, and plan state.
Future<({LearningPlanSnapshot snapshot, CoachEvaluationResult coachResult})>
persistCompletedWaitModeRun(
  Ref ref, {
  required Piece piece,
  required LearningPlanSnapshot snapshot,
  required LearningStage stage,
  required LearningSection section,
  required LearningHandScope handScope,
  required List<LearningStage> stages,
  required WaitModeRunSummary summary,
}) async {
  final nowMs = ref.read(learningClockMsProvider)();
  final stageMastery = <String, SectionMasteryRecord>{
    for (final item in stage.sections)
      item.sectionKey: ?snapshot.masteryFor(
        stage.variantId,
        stage.stageKey,
        item.sectionKey,
      ),
  };
  final coachResult = AdaptiveCoach.evaluateRun(
    planId: snapshot.plan.id,
    activeStage: stage,
    activeSection: section,
    currentHandScope: handScope,
    summary: summary,
    existingMastery: snapshot.masteryFor(
      stage.variantId,
      stage.stageKey,
      section.sectionKey,
    ),
    stageMasteryBySectionKey: stageMastery,
    allStages: stages,
    nowMs: nowMs,
  );

  final plansNotifier = ref.read(learningPlansProvider.notifier);
  await plansNotifier.recordMastery(coachResult.updatedMastery);

  final generateId = ref.read(learningIdGeneratorProvider);
  final mistakeEvents = <PracticeMistakeEvent>[
    for (final entry in summary.mistakes)
      PracticeMistakeEvent(
        id: generateId(),
        planId: snapshot.plan.id,
        pieceId: piece.id,
        variantId: stage.variantId,
        stageKey: stage.stageKey,
        sectionKey: section.sectionKey,
        measureIndex: entry.measureIndex,
        sliceIndex: entry.sliceIndex,
        clef: entry.clef,
        expectedMidiNotes: entry.expectedMidiNotes,
        playedMidiNotes: entry.playedMidiNotes,
        hesitationMs: entry.hesitationMs,
        occurredAtMs: nowMs,
      ),
  ];
  await plansNotifier.logMistakeEvents(mistakeEvents);

  final nextPlan = coachResult.actionKind == CoachActionKind.practiceWeakSection
      ? snapshot.plan.copyWith(
          weakStartMeasureIndex: coachResult.targetSection.startMeasureIndex,
          weakEndMeasureIndex: coachResult.targetSection.endMeasureIndex,
          weakSectionKey: coachResult.targetSection.sectionKey,
          updatedAtMs: nowMs,
        )
      : (coachResult.sectionJustMastered || coachResult.stageCompleted)
      ? snapshot.plan.copyWith(clearWeakSection: true, updatedAtMs: nowMs)
      : snapshot.plan.copyWith(updatedAtMs: nowMs);
  final savedPlan = await plansNotifier.savePlan(nextPlan);
  final updatedMasteryMap = Map<String, SectionMasteryRecord>.of(
    snapshot.masteryByKey,
  )..[coachResult.updatedMastery.key] = coachResult.updatedMastery;

  return (
    snapshot: LearningPlanSnapshot(
      plan: savedPlan,
      masteryByKey: updatedMasteryMap,
    ),
    coachResult: coachResult,
  );
}
