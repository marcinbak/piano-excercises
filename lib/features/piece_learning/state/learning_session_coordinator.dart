import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/stage_ladder_builder.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_helpers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_telemetry_session.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Loaded & clamped stage/section resolution ready to bind to [PiecePracticeController].
final class ResolvedLearningTarget {
  const ResolvedLearningTarget({
    required this.piece,
    required this.snapshot,
    required this.stages,
    required this.stage,
    required this.section,
    required this.rawScore,
    required this.handScope,
    required this.whiteKeys,
  });

  final Piece piece;
  final LearningPlanSnapshot snapshot;
  final List<LearningStage> stages;
  final LearningStage stage;
  final LearningSection section;
  final Score rawScore;
  final LearningHandScope handScope;
  final bool whiteKeys;
}

/// Loads initial or refreshed learning plan state for [bundle] and clamps bounds.
Future<ResolvedLearningTarget?> loadLearningTargetFromBundle(
  Ref ref, {
  required LearningPieceBundle bundle,
  required LearningSessionState currentState,
}) async {
  final stages = StageLadderBuilder.build(
    LearningStageMapper.toVariantInputs(bundle.piece, bundle.scoresByVariantId),
  );
  final snapshot = await ref
      .read(learningPlansProvider.notifier)
      .startOrResumePiece(bundle.piece, bundle.scoresByVariantId);
  if (!ref.mounted || snapshot == null) {
    return null;
  }
  final resolved = resolveLearningSessionTarget(
    bundle: bundle,
    initialSnapshot: snapshot,
    stages: stages,
    currentState: currentState,
  );
  final clampedPlan = clampWeakSectionInPlan(
    resolved.snapshot.plan,
    resolved.rawScore.measures.length,
  );
  final effectivePlan = clampedPlan == resolved.snapshot.plan
      ? resolved.snapshot.plan
      : await ref.read(learningPlansProvider.notifier).savePlan(clampedPlan);
  if (!ref.mounted) {
    return null;
  }
  return ResolvedLearningTarget(
    piece: bundle.piece,
    snapshot: LearningPlanSnapshot(
      plan: effectivePlan,
      masteryByKey: resolved.snapshot.masteryByKey,
    ),
    stages: resolved.stages,
    stage: resolved.stage,
    section: resolved.section,
    rawScore: resolved.rawScore,
    handScope: resolved.handScope,
    whiteKeys: resolved.whiteKeys,
  );
}

/// Persists a stage/section/hand transition and returns the next [ResolvedLearningTarget].
Future<ResolvedLearningTarget?> saveLearningTransitionTarget(
  Ref ref, {
  required LearningPieceBundle bundle,
  required LearningSessionState currentState,
  required LearningStage stage,
  required LearningSection section,
  required LearningHandScope handScope,
  required bool whiteKeys,
  LearningHandScope? explicitHandOverride,
  bool clearHandOverride = false,
  bool clearWeakSection = false,
}) async {
  final snapshot = currentState.snapshot;
  final rawScore = bundle.scoresByVariantId[stage.variantId];
  if (snapshot == null || rawScore == null) {
    return null;
  }
  final savedPlan = await ref
      .read(learningPlansProvider.notifier)
      .savePlan(
        snapshot.plan.copyWith(
          activeVariantId: stage.variantId,
          activeStageKey: stage.stageKey,
          activeSectionKey: section.sectionKey,
          handOverride: explicitHandOverride,
          clearHandOverride: clearHandOverride,
          clearWeakSection: clearWeakSection,
          updatedAtMs: ref.read(learningClockMsProvider)(),
        ),
      );
  if (!ref.mounted) {
    return null;
  }
  return ResolvedLearningTarget(
    piece: bundle.piece,
    snapshot: LearningPlanSnapshot(
      plan: savedPlan,
      masteryByKey: snapshot.masteryByKey,
    ),
    stages: currentState.stages,
    stage: stage,
    section: section,
    rawScore: rawScore,
    handScope: handScope,
    whiteKeys: whiteKeys,
  );
}

/// Binds [target] into [PiecePracticeController] and returns the updated [LearningSessionState].
LearningSessionState bindResolvedLearningTarget(
  Ref ref, {
  required int routeId,
  required ResolvedLearningTarget target,
  required LearningScoreCache scoreCache,
  required LearningTelemetrySession session,
  required void Function(PracticeSessionKey key) onBindPracticeKey,
  bool clearPendingCoach = false,
}) {
  final stageScore = scoreCache.resolve(
    target.rawScore,
    target.stage,
    target.whiteKeys,
  );
  final handMode = LearningStageMapper.toHandMode(target.handScope);
  final practiceKey = PracticeSessionKey(
    variantId: target.stage.variantId,
    score: stageScore,
    routeId: routeId,
  );
  final canSwitchHands =
      target.stage.voiceMode != LearningVoiceMode.melodyOnly &&
      target.rawScore.slices.any((s) => s.requiredTrebleNotes.isNotEmpty) &&
      target.rawScore.slices.any((s) => s.requiredBassNotes.isNotEmpty);

  session.coachPaused = false;
  session.pendingScopeCompletion = false;
  session.syncRouteAndTelemetryPaused(ref);

  ref.read(practiceHandModeProvider.notifier).setMode(handMode);
  final practiceCtrl = ref.read(
    piecePracticeControllerProvider(practiceKey).notifier,
  );
  practiceCtrl.setLoopRange(
    LearningStageMapper.toMeasureLoopRange(target.section),
  );
  practiceCtrl.restart();

  onBindPracticeKey(practiceKey);
  final expected = session.startForSection(
    ref,
    practiceKey: practiceKey,
    section: target.section,
    handScope: target.handScope,
  );
  session.syncRouteAndTelemetryPaused(ref);

  return LearningSessionState(
    piece: target.piece,
    snapshot: target.snapshot,
    stages: target.stages,
    activeStage: target.stage,
    activeSection: target.section,
    activeHandScope: target.handScope,
    whiteKeysEnabled: target.whiteKeys,
    canToggleWhiteKeys: target.rawScore.scale.keySignature.fifths != 0,
    canSwitchHands: canSwitchHands,
    activeScore: stageScore,
    practiceKey: practiceKey,
    isLoading: false,
    isMidiDisconnected: session.midiDisconnectedPaused,
    wrongNotesCount: 0,
    stallsCount: 0,
    expectedSlicesCount: expected,
    pendingCoachResult: clearPendingCoach ? null : null,
  );
}
