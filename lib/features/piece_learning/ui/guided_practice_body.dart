import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_controller.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_learning/ui/guided_practice_banners.dart';
import 'package:piano_exercises/features/piece_learning/ui/guided_practice_header.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Callbacks and viewport state passed from [GuidedPracticeScreen] to body widgets.
final class GuidedPracticeBodyCallbacks {
  const GuidedPracticeBodyCallbacks({
    required this.isCompactHeight,
    required this.canStartPlayback,
    required this.onRemoveAndClose,
    required this.onOpenMidiScreen,
    required this.onRotateQuarterTurn,
    required this.onExitFullscreen,
  });

  final bool isCompactHeight;
  final bool canStartPlayback;
  final VoidCallback onRemoveAndClose;
  final VoidCallback onOpenMidiScreen;
  final VoidCallback onRotateQuarterTurn;
  final VoidCallback onExitFullscreen;
}

/// Fullscreen rotated practice body for [GuidedPracticeScreen].
class GuidedFullscreenBody extends StatelessWidget {
  const GuidedFullscreenBody({
    super.key,
    required this.quarterTurns,
    required this.activeScore,
    required this.sessionState,
    required this.controller,
    required this.practiceState,
    required this.playbackState,
    required this.callbacks,
  });

  final int quarterTurns;
  final Score activeScore;
  final LearningSessionState sessionState;
  final LearningSessionController controller;
  final ({
    PracticeSessionState state,
    PiecePracticeController? controller,
    TempoPracticeState? tempoState,
  })
  practiceState;
  final ({ScorePlaybackState state, ScorePlaybackController controller})
  playbackState;
  final GuidedPracticeBodyCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    final handMode = LearningStageMapper.toHandMode(
      sessionState.activeHandScope,
    );
    return PieceScoreFullscreenView(
      quarterTurns: quarterTurns,
      isPlaying: playbackState.state.isPlaying,
      onTogglePlayback: playbackState.state.isPlaying
          ? playbackState.controller.stop
          : (callbacks.canStartPlayback
                ? () => startGuidedSectionPlayback(
                    activeScore,
                    handMode,
                    sessionState.activeSection,
                    playbackState.controller,
                  )
                : null),
      onRotateQuarterTurn: callbacks.onRotateQuarterTurn,
      onExitFullscreen: callbacks.onExitFullscreen,
      child: GuidedScoreArea(
        sessionState: sessionState,
        practiceState: practiceState.state,
        practiceController: practiceState.controller,
        tempoState: practiceState.tempoState,
        playbackSliceIndex: playbackState.state.isPlaying
            ? playbackState.state.activeSliceIndex
            : null,
        onRetry: controller.retryLoad,
        onStopPlayback: playbackState.controller.stop,
        isCompact: true,
      ),
    );
  }
}

/// Standard portrait/compact guided practice column for [GuidedPracticeScreen].
class GuidedMainPracticeBody extends StatelessWidget {
  const GuidedMainPracticeBody({
    super.key,
    required this.sessionState,
    required this.controller,
    required this.practice,
    required this.tempo,
    required this.playback,
    required this.cursor,
    required this.callbacks,
  });

  final LearningSessionState sessionState;
  final LearningSessionController controller;
  final ({PracticeSessionState? state, PiecePracticeController? controller})
  practice;
  final ({TempoPracticeState? state, TempoPracticeController? controller})
  tempo;
  final ({ScorePlaybackState state, ScorePlaybackController controller})
  playback;
  final PieceScoreCursorBarData? cursor;
  final GuidedPracticeBodyCallbacks callbacks;

  @override
  Widget build(BuildContext context) {
    final activeScore = sessionState.activeScore;
    final handMode = LearningStageMapper.toHandMode(
      sessionState.activeHandScope,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (sessionState.activeStage != null &&
            sessionState.activeSection != null &&
            sessionState.snapshot != null)
          GuidedPracticeHeader(
            sessionState: sessionState,
            tempoState: tempo.state,
            currentMeasureNumber: currentGuidedMeasureNumber(
              activeScore,
              practice.state,
            ),
            isCompact: callbacks.isCompactHeight,
            onSelectSection: (section) {
              playback.controller.stop();
              unawaited(controller.selectSection(section));
            },
            onSelectHand: (hand) {
              playback.controller.stop();
              unawaited(controller.setHandScope(hand));
            },
            onToggleWhiteKeys: (enabled) {
              playback.controller.stop();
              unawaited(controller.setWhiteKeysEnabled(enabled));
            },
            onSelectMode: (mode) {
              playback.controller.stop();
              unawaited(controller.setLearningMode(mode));
            },
            onSelectTolerance: (preset) {
              playback.controller.stop();
              unawaited(controller.setTimingTolerance(preset));
            },
            onSelectTempoSpeed: (pct) {
              playback.controller.stop();
              unawaited(controller.setTempoSpeedPercent(pct));
            },
            onRestartTempo: tempo.controller == null
                ? null
                : () {
                    playback.controller.stop();
                    tempo.controller!.startRun();
                  },
          ),
        if (sessionState.loadError != null)
          GuidedErrorBanner(
            error: sessionState.loadError!,
            onRetry: controller.retryLoad,
            onRemove: callbacks.onRemoveAndClose,
          )
        else if (sessionState.isMidiDisconnected)
          GuidedMidiDisconnectBanner(onReconnect: callbacks.onOpenMidiScreen)
        else if (sessionState.showWaitModeFallback)
          GuidedWaitFallbackBanner(
            consecutiveFailures: sessionState.consecutiveTempoFailures,
            onSwitchToWaitMode: () =>
                unawaited(controller.fallbackToWaitMode()),
          ),
        Expanded(
          child: GuidedScoreArea(
            sessionState: sessionState,
            practiceState: practice.state,
            practiceController: practice.controller,
            tempoState: tempo.state,
            playbackSliceIndex: playback.state.isPlaying
                ? playback.state.activeSliceIndex
                : null,
            onRetry: controller.retryLoad,
            onStopPlayback: playback.controller.stop,
            isCompact: callbacks.isCompactHeight,
          ),
        ),
        if (activeScore != null && practice.state != null && cursor != null)
          PieceScoreTransportDock(
            cursor: cursor!,
            isCompact: callbacks.isCompactHeight,
            playbackControls: ScorePlaybackControls(
              keyPrefix: 'learn_playback',
              isPlaying: playback.state.isPlaying,
              hasPlayableNotes: activeScore.slices.any(
                (s) => s.requiresAnyAttack,
              ),
              onPlay: () => startGuidedSectionPlayback(
                activeScore,
                handMode,
                sessionState.activeSection,
                playback.controller,
              ),
              onStop: playback.controller.stop,
            ),
          ),
      ],
    );
  }
}
