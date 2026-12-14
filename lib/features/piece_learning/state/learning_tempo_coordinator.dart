import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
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
Future<
  ({
    LearningPlanSnapshot snapshot,
    CoachEvaluationResult coachResult,
    int consecutiveFailures,
    bool tempoMastered,
    int nextSpeedPercent,
  })
>
persistCompletedTempoRun(
  Ref ref, {
  required Piece piece,
  required LearningPlanSnapshot snapshot,
  required LearningStage stage,
  required LearningSection section,
  required List<LearningStage> stages,
  required TempoRunSummary runSummary,
  required int speedPercent,
  required TimingTolerancePreset tolerance,
  required int consecutiveFailures,
}) async {
  final nowMs = ref.read(learningClockMsProvider)();
  final loopSummary = LearningStageMapper.toTempoLoopSummary(
    runSummary,
    speedPercent: speedPercent,
    tolerance: tolerance,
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
    allStages: stages,
    consecutiveFailures: consecutiveFailures,
    nowMs: nowMs,
  );

  final plansNotifier = ref.read(learningPlansProvider.notifier);
  await plansNotifier.recordMastery(coachResult.updatedMastery);

  final generateId = ref.read(learningIdGeneratorProvider);
  final mistakeEvents = <PracticeMistakeEvent>[
    for (final entry in loopSummary.mistakes)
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
        hesitationMs: 0,
        timingOffsetMs: entry.timingOffsetMs,
        occurredAtMs: nowMs,
      ),
  ];
  await plansNotifier.logMistakeEvents(mistakeEvents);

  final details = coachResult.tempoDetails!;
  final nextPlan =
      details.tempoActionKind == TempoCoachActionKind.rampWeakSection
      ? snapshot.plan.copyWith(
          weakStartMeasureIndex: coachResult.targetSection.startMeasureIndex,
          weakEndMeasureIndex: coachResult.targetSection.endMeasureIndex,
          weakSectionKey: coachResult.targetSection.sectionKey,
          tempoSpeedPercent: details.nextSpeedPercent,
          tempoTolerance: tolerance,
          updatedAtMs: nowMs,
        )
      : (details.tempoMastered
            ? snapshot.plan.copyWith(
                clearWeakSection: true,
                tempoSpeedPercent: details.nextSpeedPercent,
                tempoTolerance: tolerance,
                updatedAtMs: nowMs,
              )
            : snapshot.plan.copyWith(
                tempoSpeedPercent: details.nextSpeedPercent,
                tempoTolerance: tolerance,
                updatedAtMs: nowMs,
              ));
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
    consecutiveFailures: details.consecutiveFailures,
    tempoMastered: details.tempoMastered,
    nextSpeedPercent: details.nextSpeedPercent,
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
  try {
    final result = await persistCompletedTempoRun(
      ref,
      piece: current.piece,
      snapshot: snapshot,
      stage: stage,
      section: section,
      stages: current.stages,
      runSummary: runSummary,
      speedPercent: speedPercent,
      tolerance: current.tempoTolerance,
      consecutiveFailures: current.consecutiveTempoFailures,
    );
    if (!ref.mounted) {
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
    if (ref.mounted) {
      session.coachPaused = false;
      setState(getState().copyWith(loadError: error));
      session.syncRouteAndTelemetryPaused(ref);
    }
  }
}
