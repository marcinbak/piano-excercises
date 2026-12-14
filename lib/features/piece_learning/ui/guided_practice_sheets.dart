import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_controller.dart';
import 'package:piano_exercises/features/piece_learning/ui/learning_coach_sheet.dart';
import 'package:piano_exercises/features/piece_learning/ui/learning_stage_override_sheet.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Synchronizes playback, route pause, and Tempo-Mode mutual exclusivity.
void listenGuidedPlaybackSync(
  WidgetRef ref, {
  required int routeId,
  required ScorePlaybackSessionId playbackId,
  required TempoSessionKey? tempoKey,
}) {
  ref.listen<bool>(practicePausedProvider, (_, paused) {
    if (paused) {
      ref.read(scorePlaybackControllerProvider(playbackId).notifier).stop();
    }
  });
  ref.listen<bool>(practiceRoutePausedProvider(routeId), (_, paused) {
    if (paused) {
      ref.read(scorePlaybackControllerProvider(playbackId).notifier).stop();
    }
  });
  ref.listen<ScorePlaybackState>(scorePlaybackControllerProvider(playbackId), (
    prev,
    next,
  ) {
    if (prev?.isPlaying != next.isPlaying) {
      if (next.isPlaying && tempoKey != null) {
        ref
            .read(tempoPracticeControllerProvider(tempoKey).notifier)
            .pauseForExternalAction();
      }
      final tempoEnabled =
          tempoKey != null &&
          ref.read(tempoPracticeControllerProvider(tempoKey)).isEnabled;
      ref
          .read(practicePlaybackPausedProvider(routeId).notifier)
          .setPaused(next.isPlaying || tempoEnabled);
    }
  });
  if (tempoKey != null) {
    ref.listen<TempoPracticeState>(tempoPracticeControllerProvider(tempoKey), (
      prev,
      next,
    ) {
      if (next.isRunning && !(prev?.isRunning ?? false)) {
        ref.read(scorePlaybackControllerProvider(playbackId).notifier).stop();
      }
      if (prev?.isEnabled != next.isEnabled) {
        final playing = ref
            .read(scorePlaybackControllerProvider(playbackId))
            .isPlaying;
        ref
            .read(practicePlaybackPausedProvider(routeId).notifier)
            .setPaused(next.isEnabled || playing);
      }
    });
  }
}

/// Builds transport cursor bindings when [activeScore] and [practiceState] exist.
PieceScoreCursorBarData? buildGuidedCursorBarData({
  required Score? activeScore,
  required HandMode handMode,
  required PracticeSessionState? practiceState,
  required PiecePracticeController? practiceController,
  required ScorePlaybackController playbackController,
  required LearningMode activeMode,
  required TempoPracticeState? tempoState,
  required TempoPracticeController? tempoController,
  required VoidCallback? onOpenLoopSheet,
  required VoidCallback? onClearLoop,
}) {
  if (activeScore == null ||
      practiceState == null ||
      practiceController == null) {
    return null;
  }
  final base = buildPieceScoreCursorBarData(
    score: activeScore,
    handMode: handMode,
    sessionState: practiceState,
    controller: practiceController,
    onOpenLoopSheet: onOpenLoopSheet,
    onStopPlayback: playbackController.stop,
  );
  if (activeMode == LearningMode.tempo && tempoState != null) {
    return PieceScoreCursorBarData(
      measureNumber: tempoState.activeMeasureNumber > 0
          ? tempoState.activeMeasureNumber
          : base.measureNumber,
      measureCount: base.measureCount,
      stepControls: PieceScoreStepControls(
        onResetSlice: tempoController?.startRun,
      ),
      loopControls: PieceScoreLoopControls(
        loopLabel: base.loopLabel,
        onOpenLoopSheet: base.onOpenLoopSheet,
        onClearLoop: onClearLoop,
      ),
    );
  }
  return PieceScoreCursorBarData(
    measureNumber: base.measureNumber,
    measureCount: base.measureCount,
    stepControls: base.stepControls,
    loopControls: PieceScoreLoopControls(
      loopLabel: base.loopLabel,
      onOpenLoopSheet: base.onOpenLoopSheet,
      onClearLoop: onClearLoop,
    ),
  );
}

/// Presents [LearningCoachSheet] and dispatches the user's selected next action.
Future<void> runGuidedCoachModalFlow({
  required BuildContext context,
  required LearningSessionState sessionState,
  required LearningSessionController controller,
  required VoidCallback onBeforeModal,
  required VoidCallback onAfterModal,
}) async {
  final result = sessionState.pendingCoachResult;
  if (result == null) {
    return;
  }
  onBeforeModal();
  LearningCoachSheetAction? action;
  try {
    action = await LearningCoachSheet.show(context, result: result);
  } finally {
    onAfterModal();
  }
  if (!context.mounted) {
    return;
  }
  switch (action?.kind) {
    case LearningCoachActionKind.applyPrimary:
      if (result.actionKind == CoachActionKind.pieceCompleted) {
        controller.retryCurrentSection();
        Navigator.of(context).pop();
      } else {
        await controller.applyCoachRecommendation();
      }
    case LearningCoachActionKind.isolateHand:
      await controller.applyCoachRecommendation(
        overrideHand: action!.overrideHand,
      );
    case LearningCoachActionKind.fallbackToWaitMode:
      await controller.fallbackToWaitMode();
    case LearningCoachActionKind.retryCurrent:
    case null:
      controller.retryCurrentSection();
  }
}

/// Presents [LearningStageOverrideSheet] and executes the chosen override action.
Future<void> runGuidedOverrideModalFlow({
  required BuildContext context,
  required LearningSessionState sessionState,
  required LearningSessionController controller,
  required ScorePlaybackController playbackController,
  required PracticeSessionState? practiceState,
  required VoidCallback onBeforeModal,
  required VoidCallback onAfterModal,
  required Future<void> Function(Score, PracticeSessionState) onOpenCustomLoop,
}) async {
  if (sessionState.activeStage == null ||
      sessionState.activeSection == null ||
      sessionState.snapshot == null) {
    return;
  }
  onBeforeModal();
  LearningOverrideAction? action;
  try {
    action = await LearningStageOverrideSheet.show(
      context,
      stages: sessionState.stages,
      activeStage: sessionState.activeStage!,
      activeSection: sessionState.activeSection!,
      snapshot: sessionState.snapshot!,
      canToggleWhiteKeys: sessionState.canToggleWhiteKeys,
      whiteKeysEnabled: sessionState.whiteKeysEnabled,
    );
  } finally {
    onAfterModal();
  }
  if (!context.mounted || action == null) {
    return;
  }
  playbackController.stop();
  switch (action) {
    case LearningSelectStageAction(:final stage):
      await controller.selectStage(stage);
    case LearningSelectSectionAction(:final section):
      await controller.selectSection(section);
    case LearningToggleWhiteKeysAction(:final enabled):
      await controller.setWhiteKeysEnabled(enabled);
    case LearningOpenCustomLoopAction():
      final score = sessionState.activeScore;
      if (score != null && practiceState != null) {
        await onOpenCustomLoop(score, practiceState);
      }
    case LearningResetProgressAction():
      await controller.resetProgress();
  }
}

/// Presents [MeasureLoopSheet] and maps the result to a custom learning section range.
Future<void> runGuidedCustomLoopFlow({
  required BuildContext context,
  required Score score,
  required PracticeSessionState practiceState,
  required LearningSessionState sessionState,
  required LearningSessionController controller,
  required VoidCallback onBeforeModal,
  required VoidCallback onAfterModal,
}) async {
  onBeforeModal();
  MeasureLoopSheetResult? result;
  try {
    final initialMeasure = practiceState.activeSliceOrdinal == null
        ? 0
        : ScorePracticeNavigator.measureIndexOfSliceOrdinal(
            score,
            practiceState.activeSliceOrdinal!,
          );
    result = await MeasureLoopSheet.show(
      context,
      measures: score.measures,
      initialMeasureIndex: initialMeasure,
      currentLoop: practiceState.loopRange,
    );
  } finally {
    onAfterModal();
  }
  if (!context.mounted || result == null) {
    return;
  }
  switch (result) {
    case MeasureLoopApply(:final range):
      await controller.setCustomMeasureBounds(
        range.startMeasureIndex,
        range.endMeasureIndex,
      );
    case MeasureLoopClear():
      final first = sessionState.activeStage?.sections.first;
      if (first != null) {
        await controller.selectSection(first);
      }
  }
}
