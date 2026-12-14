import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_coach.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_telemetry_session.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';

/// Resolves active mode, timing tolerance, speed ramp, and Tempo-Mode mastery for a section.
({
  LearningMode activeMode,
  TimingTolerancePreset tolerance,
  int speedPercent,
  bool tempoMastered,
})
resolveTempoPreferences({
  required LearningPlanSnapshot snapshot,
  required LearningStage stage,
  required LearningSection section,
}) {
  final plan = snapshot.plan;
  final tolerance =
      plan.tempoTolerance ??
      TempoRampCoach.defaultToleranceForTier(stage.variantTier);
  final speedPercent = plan.tempoSpeedPercent ?? 100;
  final mastery = snapshot.masteryFor(
    stage.variantId,
    stage.stageKey,
    section.sectionKey,
  );
  return (
    activeMode: plan.activeMode,
    tolerance: tolerance,
    speedPercent: speedPercent,
    tempoMastered: mastery?.isTempoMastered ?? false,
  );
}

/// Synchronizes [TempoPracticeController] config and active state with resolved section target.
void bindTempoPracticeForTarget(
  Ref ref, {
  required TempoSessionKey tempoKey,
  required LearningMode activeMode,
  required TimingTolerancePreset tolerance,
  required int speedPercent,
  required LearningSection section,
  required void Function(TempoSessionKey key) onBindTempoKey,
}) {
  final ctrl = ref.read(tempoPracticeControllerProvider(tempoKey).notifier);
  ctrl.configure(
    tolerance: LearningStageMapper.toTimingTolerance(tolerance),
    speedPercent: speedPercent,
    loopRange: LearningStageMapper.toMeasureLoopRange(section),
    updateLoopRange: true,
  );
  onBindTempoKey(tempoKey);
  if (activeMode == LearningMode.tempo) {
    final alreadyEnabled = ref
        .read(tempoPracticeControllerProvider(tempoKey))
        .isEnabled;
    if (alreadyEnabled) {
      ctrl.startRun();
    } else {
      ctrl.setEnabled(true);
    }
  } else {
    ctrl.setEnabled(false);
  }
}

/// Evaluates a completed Tempo-Mode loop and persists mastery, `timingOffsetMs` logs, and plan ramp state.
/// Returns `null` if [isStale] flips before persistence completes so stale plans never overwrite newer state.
Future<
  ({
    LearningPlanSnapshot snapshot,
    CoachEvaluationResult coachResult,
    int consecutiveFailures,
    bool tempoMastered,
  })?
>
persistCompletedTempoRun(
  Ref ref, {
  required LearningSessionState currentState,
  required TempoRunSummary runSummary,
  required int speedPercent,
  bool Function()? isStale,
}) async {
  final snapshot = currentState.snapshot!;
  final stage = currentState.activeStage!;
  final section = currentState.activeSection!;
  final nowMs = ref.read(learningClockMsProvider)();
  final loopSummary = LearningStageMapper.toTempoLoopSummary(
    runSummary,
    speedPercent: speedPercent,
    tolerance: currentState.tempoTolerance,
  );
  final stageMastery = <String, SectionMasteryRecord>{
    for (final item in stage.sections)
      item.sectionKey: ?snapshot.masteryFor(
        stage.variantId,
        stage.stageKey,
        item.sectionKey,
      ),
  };
  final coachResult = TempoRampCoach.evaluateRun(
    planId: snapshot.plan.id,
    activeStage: stage,
    activeSection: section,
    summary: loopSummary,
    existingMastery: snapshot.masteryFor(
      stage.variantId,
      stage.stageKey,
      section.sectionKey,
    ),
    stageMasteryBySectionKey: stageMastery,
    allStages: currentState.stages,
    consecutiveFailures: currentState.consecutiveTempoFailures,
    nowMs: nowMs,
  );
  return _persistTempoTelemetryAndPlan(
    ref,
    currentState: currentState,
    loopSummary: loopSummary,
    coachResult: coachResult,
    timing: (speedPercent: speedPercent, nowMs: nowMs),
    isStale: isStale,
  );
}

Future<
  ({
    LearningPlanSnapshot snapshot,
    CoachEvaluationResult coachResult,
    int consecutiveFailures,
    bool tempoMastered,
  })?
>
_persistTempoTelemetryAndPlan(
  Ref ref, {
  required LearningSessionState currentState,
  required TempoLoopSummary loopSummary,
  required CoachEvaluationResult coachResult,
  required ({int speedPercent, int nowMs}) timing,
  bool Function()? isStale,
}) async {
  if (isStale?.call() ?? false) {
    return null;
  }
  final snapshot = currentState.snapshot!;
  final stage = currentState.activeStage!;
  final section = currentState.activeSection!;
  final plansNotifier = ref.read(learningPlansProvider.notifier);
  await plansNotifier.recordMastery(coachResult.updatedMastery);
  if (isStale?.call() ?? false) {
    return null;
  }

  final generateId = ref.read(learningIdGeneratorProvider);
  final mistakeEvents = <PracticeMistakeEvent>[
    for (final entry in loopSummary.mistakes)
      PracticeMistakeEvent(
        id: generateId(),
        planId: snapshot.plan.id,
        pieceId: currentState.piece.id,
        variantId: stage.variantId,
        stageKey: stage.stageKey,
        sectionKey: section.sectionKey,
        measureIndex: entry.measureIndex,
        sliceIndex: entry.sliceIndex,
        clef: entry.clef,
        expectedMidiNotes: entry.expectedMidiNotes,
        playedMidiNotes: entry.playedMidiNotes,
        hesitationMs: 0,
        timingOffsetMs: entry.timingOffsetMs,
        occurredAtMs: timing.nowMs,
      ),
  ];
  await plansNotifier.logMistakeEvents(mistakeEvents);
  if (isStale?.call() ?? false) {
    return null;
  }

  final details = coachResult.tempoDetails!;
  // Preserve current run speed on plan until user accepts the coach recommendation.
  final nextPlan =
      details.tempoActionKind == TempoCoachActionKind.rampWeakSection
      ? snapshot.plan.copyWith(
          weakStartMeasureIndex: coachResult.targetSection.startMeasureIndex,
          weakEndMeasureIndex: coachResult.targetSection.endMeasureIndex,
          weakSectionKey: coachResult.targetSection.sectionKey,
          tempoSpeedPercent: timing.speedPercent,
          tempoTolerance: currentState.tempoTolerance,
          updatedAtMs: timing.nowMs,
        )
      : snapshot.plan.copyWith(
          clearWeakSection: details.tempoMastered,
          tempoSpeedPercent: timing.speedPercent,
          tempoTolerance: currentState.tempoTolerance,
          updatedAtMs: timing.nowMs,
        );
  final savedPlan = await plansNotifier.savePlan(nextPlan);
  if (isStale?.call() ?? false) {
    return null;
  }
  final updatedMasteryMap = Map<String, SectionMasteryRecord>.of(
    snapshot.masteryByKey,
  )..[coachResult.updatedMastery.key] = coachResult.updatedMastery;

  return (
    snapshot: LearningPlanSnapshot(
      plan: savedPlan,
      masteryByKey: updatedMasteryMap,
    ),
    coachResult: coachResult,
    consecutiveFailures: details.consecutiveFailures,
    tempoMastered: details.tempoMastered,
  );
}

/// Persists Tempo-Mode plan preferences (`activeMode`, `tempoTolerance`, `tempoSpeedPercent`).
Future<LearningPlanSnapshot?> saveTempoPreferencePlan(
  Ref ref, {
  required LearningPlanSnapshot? snapshot,
  LearningMode? activeMode,
  TimingTolerancePreset? tempoTolerance,
  int? tempoSpeedPercent,
}) async {
  if (snapshot == null) {
    return null;
  }
  final saved = await ref
      .read(learningPlansProvider.notifier)
      .savePlan(
        snapshot.plan.copyWith(
          activeMode: activeMode,
          tempoTolerance: tempoTolerance,
          tempoSpeedPercent: tempoSpeedPercent,
          updatedAtMs: ref.read(learningClockMsProvider)(),
        ),
      );
  if (!ref.mounted) {
    return null;
  }
  return LearningPlanSnapshot(plan: saved, masteryByKey: snapshot.masteryByKey);
}

/// Switches [LearningMode] (`Wait <-> Tempo`), syncs controllers, and persists the plan.
Future<void> switchLearningModeFlow(
  Ref ref, {
  required LearningMode mode,
  required LearningSessionState Function() getState,
  required void Function(LearningSessionState) setState,
  required LearningTelemetrySession session,
  required void Function() onResetTelemetry,
}) async {
  final current = getState();
  if (!ref.mounted || current.activeMode == mode) {
    return;
  }
  session.bumpSessionGeneration();
  session.coachPaused = false;
  session.pendingScopeCompletion = false;
  setState(
    current.copyWith(
      activeMode: mode,
      consecutiveTempoFailures: 0,
      clearPendingCoach: true,
    ),
  );
  session.syncRouteAndTelemetryPaused(ref);

  final tempoKey = current.tempoKey;
  final practiceKey = current.practiceKey;
  if (tempoKey != null) {
    final tempoCtrl = ref.read(
      tempoPracticeControllerProvider(tempoKey).notifier,
    );
    tempoCtrl.configure(
      tolerance: LearningStageMapper.toTimingTolerance(current.tempoTolerance),
      speedPercent: current.tempoSpeedPercent,
      loopRange: current.activeSection == null
          ? null
          : LearningStageMapper.toMeasureLoopRange(current.activeSection!),
      updateLoopRange: current.activeSection != null,
    );
    tempoCtrl.setEnabled(mode == LearningMode.tempo);
  }
  if (mode == LearningMode.wait && practiceKey != null) {
    ref.read(piecePracticeControllerProvider(practiceKey).notifier).restart();
    onResetTelemetry();
  }
  final saved = await saveTempoPreferencePlan(
    ref,
    snapshot: getState().snapshot,
    activeMode: mode,
  );
  if (ref.mounted && saved != null) {
    setState(getState().copyWith(snapshot: saved));
  }
}

/// Updates [TimingTolerancePreset] on state, active controller, and SQLite plan.
Future<void> updateTempoToleranceFlow(
  Ref ref, {
  required TimingTolerancePreset preset,
  required LearningSessionState Function() getState,
  required void Function(LearningSessionState) setState,
}) async {
  final current = getState();
  if (!ref.mounted || current.tempoTolerance == preset) {
    return;
  }
  setState(current.copyWith(tempoTolerance: preset));
  if (current.tempoKey != null) {
    ref
        .read(tempoPracticeControllerProvider(current.tempoKey!).notifier)
        .setTolerance(LearningStageMapper.toTimingTolerance(preset));
  }
  final saved = await saveTempoPreferencePlan(
    ref,
    snapshot: getState().snapshot,
    tempoTolerance: preset,
  );
  if (ref.mounted && saved != null) {
    setState(getState().copyWith(snapshot: saved));
  }
}

/// Updates Tempo speed percentage (`70`/`85`/`100`) on state, controller, and SQLite plan.
Future<void> updateTempoSpeedFlow(
  Ref ref, {
  required int speedPercent,
  required LearningSessionState Function() getState,
  required void Function(LearningSessionState) setState,
}) async {
  final current = getState();
  if (!ref.mounted || current.tempoSpeedPercent == speedPercent) {
    return;
  }
  setState(current.copyWith(tempoSpeedPercent: speedPercent));
  if (current.tempoKey != null) {
    ref
        .read(tempoPracticeControllerProvider(current.tempoKey!).notifier)
        .setSpeedPercent(speedPercent);
  }
  final saved = await saveTempoPreferencePlan(
    ref,
    snapshot: getState().snapshot,
    tempoSpeedPercent: speedPercent,
  );
  if (ref.mounted && saved != null) {
    setState(getState().copyWith(snapshot: saved));
  }
}

/// Completes a Tempo-Mode loop, updating ramp state, `timingOffsetMs` logs, and coach pause.
Future<void> runCompletedTempoLoopFlow(
  Ref ref, {
  required TempoRunSummary runSummary,
  required int speedPercent,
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
  final expectedGeneration = session.sessionGeneration;
  bool isStale() =>
      !ref.mounted || session.sessionGeneration != expectedGeneration;
  try {
    final result = await persistCompletedTempoRun(
      ref,
      currentState: current,
      runSummary: runSummary,
      speedPercent: speedPercent,
      isStale: isStale,
    );
    if (result == null || isStale()) {
      return;
    }
    session.coachPaused = true;
    setState(
      getState().copyWith(
        snapshot: result.snapshot,
        pendingCoachResult: result.coachResult,
        consecutiveTempoFailures: result.consecutiveFailures,
        tempoMastered: result.tempoMastered,
      ),
    );
    session.syncRouteAndTelemetryPaused(ref);
  } on Object catch (error) {
    if (ref.mounted && session.sessionGeneration == expectedGeneration) {
      session.coachPaused = false;
      setState(getState().copyWith(loadError: error));
      session.syncRouteAndTelemetryPaused(ref);
    }
  }
}
