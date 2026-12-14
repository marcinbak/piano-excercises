import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/stage_ladder_builder.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_helpers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_telemetry_session.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_tempo_coordinator.dart';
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

/// Persists a stage/section/hand/mode transition and returns the next [ResolvedLearningTarget].
Future<ResolvedLearningTarget?> saveLearningTransitionTarget(
  Ref ref, {
  required LearningPieceBundle bundle,
  required LearningSessionState currentState,
  required LearningStage stage,
  required LearningSection section,
  required LearningHandScope handScope,
  required bool whiteKeys,
  LearningHandScope? explicitHandOverride,
  LearningMode? activeMode,
  TimingTolerancePreset? tempoTolerance,
  int? tempoSpeedPercent,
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
          activeMode: activeMode,
          tempoTolerance: tempoTolerance,
          tempoSpeedPercent: tempoSpeedPercent,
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

/// Executes a persisted stage/section/hand/mode transition and updates session state.
Future<void> runLearningTransitionFlow(
  Ref ref, {
  required int routeId,
  required LearningPieceBundle? bundle,
  required LearningSessionState Function() getState,
  required void Function(LearningSessionState) setState,
  required LearningScoreCache scoreCache,
  required LearningTelemetrySession session,
  required void Function(PracticeSessionKey key) onBindPracticeKey,
  required void Function(TempoSessionKey key) onBindTempoKey,
  required LearningStage stage,
  required LearningSection section,
  required LearningHandScope handScope,
  required bool whiteKeys,
  LearningHandScope? explicitHandOverride,
  LearningMode? activeMode,
  TimingTolerancePreset? tempoTolerance,
  int? tempoSpeedPercent,
  int? consecutiveTempoFailures,
  bool clearHandOverride = false,
  bool clearWeakSection = false,
  bool clearPendingCoach = false,
  bool ignoreLock = false,
}) async {
  final current = getState();
  if (bundle == null || !ref.mounted) {
    return;
  }
  if (!ignoreLock && current.isTransitioning) {
    return;
  }
  setState(current.copyWith(isTransitioning: true));
  try {
    final target = await saveLearningTransitionTarget(
      ref,
      bundle: bundle,
      currentState: getState(),
      stage: stage,
      section: section,
      handScope: handScope,
      whiteKeys: whiteKeys,
      explicitHandOverride: explicitHandOverride,
      activeMode: activeMode,
      tempoTolerance: tempoTolerance,
      tempoSpeedPercent: tempoSpeedPercent,
      clearHandOverride: clearHandOverride,
      clearWeakSection: clearWeakSection,
    );
    if (!ref.mounted || target == null) {
      return;
    }
    setState(
      bindResolvedLearningTarget(
        ref,
        routeId: routeId,
        target: target,
        scoreCache: scoreCache,
        session: session,
        onBindPracticeKey: onBindPracticeKey,
        onBindTempoKey: onBindTempoKey,
        consecutiveTempoFailures:
            consecutiveTempoFailures ?? getState().consecutiveTempoFailures,
        clearPendingCoach: clearPendingCoach,
      ),
    );
  } on Object catch (error) {
    if (ref.mounted) {
      setState(getState().copyWith(loadError: error));
    }
  } finally {
    if (ref.mounted) {
      setState(getState().copyWith(isTransitioning: false));
    }
  }
}

/// Resets persisted piece mastery/mistakes and transitions back to stage 0.
Future<void> runLearningResetProgressFlow(
  Ref ref, {
  required LearningSessionState Function() getState,
  required void Function(LearningSessionState) setState,
  required Future<void> Function({
    required LearningStage stage,
    required LearningSection section,
    required LearningHandScope handScope,
    required bool whiteKeys,
    LearningMode? activeMode,
    int? tempoSpeedPercent,
    int? consecutiveTempoFailures,
    bool clearHandOverride,
    bool clearWeakSection,
    bool clearPendingCoach,
    bool ignoreLock,
  })
  onTransition,
}) async {
  final current = getState();
  final stages = current.stages;
  if (stages.isEmpty ||
      current.snapshot == null ||
      !ref.mounted ||
      current.isTransitioning) {
    return;
  }
  setState(current.copyWith(isTransitioning: true));
  try {
    final fresh = await resetPieceLearningSnapshot(
      ref,
      pieceId: current.piece.id,
    );
    if (!ref.mounted) {
      return;
    }
    if (fresh != null) {
      setState(getState().copyWith(snapshot: fresh));
    }
    final first = stages.first;
    await onTransition(
      stage: first,
      section: first.sections.first,
      handScope: first.handScope,
      whiteKeys: first.keyMode == LearningKeyMode.naturalKey,
      activeMode: LearningMode.wait,
      tempoSpeedPercent: 100,
      consecutiveTempoFailures: 0,
      clearHandOverride: true,
      clearWeakSection: true,
      clearPendingCoach: true,
      ignoreLock: true,
    );
  } on Object catch (error) {
    if (ref.mounted) {
      setState(getState().copyWith(loadError: error));
    }
  } finally {
    if (ref.mounted) {
      setState(getState().copyWith(isTransitioning: false));
    }
  }
}

/// Resets persisted piece mastery/mistakes and returns refreshed snapshot for stage 0.
Future<LearningPlanSnapshot?> resetPieceLearningSnapshot(
  Ref ref, {
  required String pieceId,
}) async {
  await ref.read(learningPlansProvider.notifier).resetPieceProgress(pieceId);
  if (!ref.mounted) {
    return null;
  }
  return ref.read(learningRepositoryProvider).getPlanForPiece(pieceId);
}

/// Applies the pending Wait-Mode or Tempo-Mode coach recommendation via [onTransition].
Future<void> applyLearningCoachFlow(
  Ref ref, {
  required LearningSessionState currentState,
  required LearningHandScope? overrideHand,
  required Future<void> Function() onFallbackToWaitMode,
  required Future<void> Function({
    required LearningStage stage,
    required LearningSection section,
    required LearningHandScope handScope,
    required bool whiteKeys,
    LearningHandScope? explicitHandOverride,
    int? tempoSpeedPercent,
    int? consecutiveTempoFailures,
    bool clearHandOverride,
    bool clearPendingCoach,
  })
  onTransition,
}) async {
  final coach = currentState.pendingCoachResult;
  if (coach == null) {
    return;
  }
  final tempoDetails = coach.tempoDetails;
  final nextStage = coach.targetStage;
  final sameStage = nextStage.stageKey == currentState.activeStage?.stageKey;
  await onTransition(
    stage: nextStage,
    section: coach.targetSection,
    handScope:
        overrideHand ??
        (sameStage ? currentState.activeHandScope : nextStage.handScope),
    whiteKeys: sameStage
        ? currentState.whiteKeysEnabled
        : (nextStage.keyMode == LearningKeyMode.naturalKey),
    explicitHandOverride:
        overrideHand ??
        (sameStage ? currentState.snapshot?.plan.handOverride : null),
    tempoSpeedPercent: tempoDetails?.nextSpeedPercent,
    consecutiveTempoFailures: tempoDetails?.consecutiveFailures ?? 0,
    clearHandOverride: overrideHand == null && !sameStage,
    clearPendingCoach: true,
  );
}

/// Evaluates and persists a completed Wait-Mode run with coach pause synchronization.
Future<void> runCompletedWaitFlow(
  Ref ref, {
  required LearningSessionState Function() getState,
  required void Function(LearningSessionState) setState,
  required LearningTelemetrySession session,
}) async {
  final current = getState();
  final snapshot = current.snapshot;
  final stage = current.activeStage;
  final section = current.activeSection;
  if (!ref.mounted || snapshot == null || stage == null || section == null) {
    return;
  }
  try {
    final result = await persistCompletedWaitModeRun(
      ref,
      piece: current.piece,
      snapshot: snapshot,
      stage: stage,
      section: section,
      handScope: current.activeHandScope,
      stages: current.stages,
      summary: session.telemetry.summarize(),
    );
    if (!ref.mounted) {
      return;
    }
    session.coachPaused = true;
    setState(
      getState().copyWith(
        snapshot: result.snapshot,
        pendingCoachResult: result.coachResult,
      ),
    );
    session.syncRouteAndTelemetryPaused(ref);
  } on Object catch (error) {
    if (ref.mounted) {
      session.coachPaused = false;
      session.pendingScopeCompletion = false;
      setState(getState().copyWith(loadError: error));
      session.syncRouteAndTelemetryPaused(ref);
    }
  }
}

/// Binds [target] into [PiecePracticeController] and [TempoPracticeController].
LearningSessionState bindResolvedLearningTarget(
  Ref ref, {
  required int routeId,
  required ResolvedLearningTarget target,
  required LearningScoreCache scoreCache,
  required LearningTelemetrySession session,
  required void Function(PracticeSessionKey key) onBindPracticeKey,
  required void Function(TempoSessionKey key) onBindTempoKey,
  int consecutiveTempoFailures = 0,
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
  final tempoPrefs = resolveTempoPreferences(
    snapshot: target.snapshot,
    stage: target.stage,
    section: target.section,
  );
  final tempoKey = TempoSessionKey(
    variantId: target.stage.variantId,
    score: stageScore,
    routeId: routeId,
    defaultTolerance: LearningStageMapper.toTimingTolerance(
      tempoPrefs.tolerance,
    ),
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

  bindTempoPracticeForTarget(
    ref,
    tempoKey: tempoKey,
    activeMode: tempoPrefs.activeMode,
    tolerance: tempoPrefs.tolerance,
    speedPercent: tempoPrefs.speedPercent,
    section: target.section,
    onBindTempoKey: onBindTempoKey,
  );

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
    tempoKey: tempoKey,
    activeMode: tempoPrefs.activeMode,
    tempoTolerance: tempoPrefs.tolerance,
    tempoSpeedPercent: tempoPrefs.speedPercent,
    tempoMastered: tempoPrefs.tempoMastered,
    consecutiveTempoFailures: consecutiveTempoFailures,
    isLoading: false,
    isMidiDisconnected: session.midiDisconnectedPaused,
    wrongNotesCount: 0,
    stallsCount: 0,
    expectedSlicesCount: expected,
    pendingCoachResult: clearPendingCoach ? null : null,
  );
}
