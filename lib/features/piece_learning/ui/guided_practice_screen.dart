import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_controller.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_learning/ui/guided_practice_banners.dart';
import 'package:piano_exercises/features/piece_learning/ui/guided_practice_header.dart';
import 'package:piano_exercises/features/piece_learning/ui/guided_practice_sheets.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Guided Wait-Mode learning screen pairing stage/section coaching with grand-staff practice.
class GuidedPracticeScreen extends ConsumerStatefulWidget {
  const GuidedPracticeScreen({super.key, required this.piece});

  final Piece piece;

  @override
  ConsumerState<GuidedPracticeScreen> createState() =>
      _GuidedPracticeScreenState();
}

class _GuidedPracticeScreenState extends ConsumerState<GuidedPracticeScreen> {
  static int _nextRouteId = 10000;

  late final int _routeId = _nextRouteId++;
  late final ScorePlaybackSessionId _playbackId = ScorePlaybackSessionId(
    'learning_route_$_routeId',
  );
  late final LearningSessionKey _sessionKey = LearningSessionKey(
    piece: widget.piece,
    routeId: _routeId,
  );

  int _modalPauseDepth = 0;
  bool _isFullscreen = false;
  int? _quarterTurns;
  bool _isPresentingSheet = false;

  @override
  void dispose() {
    if (_isFullscreen) {
      unawaited(setFullscreenSystemUiMode(fullscreen: false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Retain autoDispose route pause and hand providers across async score loading.
    ref.listen<bool>(practiceRoutePausedProvider(_routeId), (_, _) {});
    ref.listen<bool>(practicePlaybackPausedProvider(_routeId), (_, _) {});
    ref.listen<HandMode>(practiceHandModeProvider, (_, _) {});
    ref.listen<LearningSessionState>(
      learningSessionControllerProvider(_sessionKey),
      (prev, next) {
        if (prev?.pendingCoachResult == null &&
            next.pendingCoachResult != null &&
            !_isPresentingSheet &&
            _modalPauseDepth == 0) {
          _schedulePendingCoachIfNeeded();
        }
      },
    );
    final sessionState = ref.watch(
      learningSessionControllerProvider(_sessionKey),
    );
    final controller = ref.read(
      learningSessionControllerProvider(_sessionKey).notifier,
    );
    final tempoKey = sessionState.tempoKey;
    final tempoState = tempoKey == null
        ? null
        : ref.watch(tempoPracticeControllerProvider(tempoKey));
    final tempoController = tempoKey == null
        ? null
        : ref.read(tempoPracticeControllerProvider(tempoKey).notifier);
    listenGuidedPlaybackSync(
      ref,
      routeId: _routeId,
      playbackId: _playbackId,
      tempoKey: tempoKey,
    );
    final practiceKey = sessionState.practiceKey;
    final practiceState = practiceKey == null
        ? null
        : ref.watch(piecePracticeControllerProvider(practiceKey));
    final practiceController = practiceKey == null
        ? null
        : ref.read(piecePracticeControllerProvider(practiceKey).notifier);
    final playbackState = ref.watch(
      scorePlaybackControllerProvider(_playbackId),
    );
    final playbackController = ref.read(
      scorePlaybackControllerProvider(_playbackId).notifier,
    );
    final canStartPlayback = ref.watch(canStartScorePlaybackProvider);

    final screenSize = MediaQuery.sizeOf(context);
    final isCompactHeight = screenSize.height < 480;
    final activeScore = sessionState.activeScore;
    final handMode = LearningStageMapper.toHandMode(
      sessionState.activeHandScope,
    );

    final cursor = buildGuidedCursorBarData(
      activeScore: activeScore,
      handMode: handMode,
      practiceState: practiceState,
      practiceController: practiceController,
      playbackController: playbackController,
      activeMode: sessionState.activeMode,
      tempoState: tempoState,
      tempoController: tempoController,
      onOpenLoopSheet:
          (activeScore == null ||
              activeScore.measures.isEmpty ||
              practiceState == null)
          ? null
          : () => unawaited(
              _openCustomLoopSheet(activeScore, practiceState, sessionState),
            ),
      onClearLoop:
          (sessionState.activeStage == null ||
              sessionState.activeSection == null ||
              sessionState.activeSection!.sectionKey ==
                  sessionState.activeStage!.sections.first.sectionKey)
          ? null
          : () => unawaited(
              controller.selectSection(
                sessionState.activeStage!.sections.first,
              ),
            ),
    );

    return PopScope(
      canPop: !_isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isFullscreen) {
          _exitFullscreen();
        }
      },
      child: Scaffold(
        appBar: _isFullscreen
            ? null
            : AppBar(
                toolbarHeight: isCompactHeight ? 48 : null,
                title: Text(
                  sessionState.piece.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                actions: <Widget>[
                  IconButton(
                    key: const ValueKey<String>(
                      'learning_stage_override_button',
                    ),
                    tooltip: 'Stages & Overrides',
                    icon: const Icon(Icons.tune_rounded),
                    onPressed:
                        (sessionState.isLoading ||
                            sessionState.activeStage == null ||
                            sessionState.isTransitioning)
                        ? null
                        : () => unawaited(
                            _openOverrideSheet(sessionState, practiceState),
                          ),
                  ),
                  IconButton(
                    key: const ValueKey<String>('learning_fullscreen_button'),
                    tooltip: 'Fullscreen',
                    icon: const Icon(Icons.fullscreen),
                    onPressed: activeScore == null
                        ? null
                        : () => _enterFullscreen(screenSize),
                  ),
                  MidiStatusActionButton(
                    onBeforeOpen: _pauseBeforeModal,
                    onAfterClose: _restoreAfterModal,
                  ),
                ],
              ),
        body: SafeArea(
          child: _isFullscreen && activeScore != null && practiceState != null
              ? PieceScoreFullscreenView(
                  quarterTurns:
                      _quarterTurns ??
                      defaultFullscreenQuarterTurns(screenSize),
                  isPlaying: playbackState.isPlaying,
                  onTogglePlayback: playbackState.isPlaying
                      ? playbackController.stop
                      : (canStartPlayback
                            ? () => startGuidedSectionPlayback(
                                activeScore,
                                handMode,
                                sessionState.activeSection,
                                playbackController,
                              )
                            : null),
                  onRotateQuarterTurn: () => setState(() {
                    final current =
                        _quarterTurns ??
                        defaultFullscreenQuarterTurns(screenSize);
                    _quarterTurns = (current + 1) % 4;
                  }),
                  onExitFullscreen: _exitFullscreen,
                  child: GuidedScoreArea(
                    sessionState: sessionState,
                    practiceState: practiceState,
                    practiceController: practiceController,
                    tempoState: tempoState,
                    playbackSliceIndex: playbackState.isPlaying
                        ? playbackState.activeSliceIndex
                        : null,
                    onRetry: controller.retryLoad,
                    onStopPlayback: playbackController.stop,
                    isCompact: true,
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (sessionState.activeStage != null &&
                        sessionState.activeSection != null &&
                        sessionState.snapshot != null)
                      GuidedPracticeHeader(
                        sessionState: sessionState,
                        tempoState: tempoState,
                        currentMeasureNumber: currentGuidedMeasureNumber(
                          activeScore,
                          practiceState,
                        ),
                        isCompact: isCompactHeight,
                        onSelectSection: (section) {
                          playbackController.stop();
                          unawaited(controller.selectSection(section));
                        },
                        onSelectHand: (hand) {
                          playbackController.stop();
                          unawaited(controller.setHandScope(hand));
                        },
                        onToggleWhiteKeys: (enabled) {
                          playbackController.stop();
                          unawaited(controller.setWhiteKeysEnabled(enabled));
                        },
                        onSelectMode: (mode) {
                          playbackController.stop();
                          unawaited(controller.setLearningMode(mode));
                        },
                        onSelectTolerance: (preset) {
                          playbackController.stop();
                          unawaited(controller.setTimingTolerance(preset));
                        },
                        onSelectTempoSpeed: (pct) {
                          playbackController.stop();
                          unawaited(controller.setTempoSpeedPercent(pct));
                        },
                        onRestartTempo: tempoController == null
                            ? null
                            : () {
                                playbackController.stop();
                                tempoController.startRun();
                              },
                      ),
                    if (sessionState.loadError != null)
                      GuidedErrorBanner(
                        error: sessionState.loadError!,
                        onRetry: controller.retryLoad,
                        onRemove: () => unawaited(_removeAndClose()),
                      )
                    else if (sessionState.isMidiDisconnected)
                      GuidedMidiDisconnectBanner(
                        onReconnect: () => unawaited(_openMidiScreen()),
                      )
                    else if (sessionState.showWaitModeFallback)
                      GuidedWaitFallbackBanner(
                        consecutiveFailures:
                            sessionState.consecutiveTempoFailures,
                        onSwitchToWaitMode: () =>
                            unawaited(controller.fallbackToWaitMode()),
                      ),
                    Expanded(
                      child: GuidedScoreArea(
                        sessionState: sessionState,
                        practiceState: practiceState,
                        practiceController: practiceController,
                        tempoState: tempoState,
                        playbackSliceIndex: playbackState.isPlaying
                            ? playbackState.activeSliceIndex
                            : null,
                        onRetry: controller.retryLoad,
                        onStopPlayback: playbackController.stop,
                        isCompact: isCompactHeight,
                      ),
                    ),
                    if (activeScore != null && practiceState != null)
                      PieceScoreTransportDock(
                        cursor: cursor,
                        isCompact: isCompactHeight,
                        playbackControls: ScorePlaybackControls(
                          keyPrefix: 'learn_playback',
                          isPlaying: playbackState.isPlaying,
                          hasPlayableNotes: activeScore.slices.any(
                            (s) => s.requiresAnyAttack,
                          ),
                          onPlay: () => startGuidedSectionPlayback(
                            activeScore,
                            handMode,
                            sessionState.activeSection,
                            playbackController,
                          ),
                          onStop: playbackController.stop,
                        ),
                      ),
                  ],
                ),
        ),
      ),
    );
  }

  void _pauseBeforeModal() {
    ref.read(scorePlaybackControllerProvider(_playbackId).notifier).stop();
    if (_modalPauseDepth == 0) {
      ref
          .read(learningSessionControllerProvider(_sessionKey).notifier)
          .setModalPaused(true);
    }
    _modalPauseDepth += 1;
  }

  void _restoreAfterModal() {
    if (_modalPauseDepth > 0) {
      _modalPauseDepth -= 1;
    }
    if (!mounted || _modalPauseDepth > 0) {
      return;
    }
    ref
        .read(learningSessionControllerProvider(_sessionKey).notifier)
        .setModalPaused(false);
    _schedulePendingCoachIfNeeded();
  }

  void _schedulePendingCoachIfNeeded() {
    if (!mounted || _isPresentingSheet || _modalPauseDepth > 0) {
      return;
    }
    final latest = ref.read(learningSessionControllerProvider(_sessionKey));
    if (latest.pendingCoachResult == null || latest.loadError != null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _isPresentingSheet || _modalPauseDepth > 0) {
        return;
      }
      final current = ref.read(learningSessionControllerProvider(_sessionKey));
      if (current.pendingCoachResult != null && current.loadError == null) {
        unawaited(_presentCoachSheet(current));
      }
    });
  }

  Future<void> _presentCoachSheet(LearningSessionState sessionState) async {
    if (_isPresentingSheet) return;
    _isPresentingSheet = true;
    try {
      await runGuidedCoachModalFlow(
        context: context,
        sessionState: sessionState,
        controller: ref.read(
          learningSessionControllerProvider(_sessionKey).notifier,
        ),
        onBeforeModal: _pauseBeforeModal,
        onAfterModal: _restoreAfterModal,
      );
    } finally {
      _isPresentingSheet = false;
    }
  }

  Future<void> _openOverrideSheet(
    LearningSessionState sessionState,
    PracticeSessionState? practiceState,
  ) async {
    if (_isPresentingSheet) return;
    _isPresentingSheet = true;
    try {
      await runGuidedOverrideModalFlow(
        context: context,
        sessionState: sessionState,
        controller: ref.read(
          learningSessionControllerProvider(_sessionKey).notifier,
        ),
        playbackController: ref.read(
          scorePlaybackControllerProvider(_playbackId).notifier,
        ),
        practiceState: practiceState,
        onBeforeModal: _pauseBeforeModal,
        onAfterModal: _restoreAfterModal,
        onOpenCustomLoop: (score, pState) => _openCustomLoopSheet(
          score,
          pState,
          sessionState,
          bypassGuard: true,
        ),
      );
    } finally {
      _isPresentingSheet = false;
      _schedulePendingCoachIfNeeded();
    }
  }

  Future<void> _openCustomLoopSheet(
    Score score,
    PracticeSessionState practiceState,
    LearningSessionState sessionState, {
    bool bypassGuard = false,
  }) async {
    if (!bypassGuard && _isPresentingSheet) return;
    final ownsGuard = !bypassGuard;
    if (ownsGuard) _isPresentingSheet = true;
    try {
      await runGuidedCustomLoopFlow(
        context: context,
        score: score,
        practiceState: practiceState,
        sessionState: sessionState,
        controller: ref.read(
          learningSessionControllerProvider(_sessionKey).notifier,
        ),
        onBeforeModal: _pauseBeforeModal,
        onAfterModal: _restoreAfterModal,
      );
    } finally {
      if (ownsGuard) {
        _isPresentingSheet = false;
        _schedulePendingCoachIfNeeded();
      }
    }
  }

  Future<void> _openMidiScreen() async {
    if (_isPresentingSheet) return;
    _isPresentingSheet = true;
    _pauseBeforeModal();
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const MidiConnectionScreen()),
      );
    } finally {
      _isPresentingSheet = false;
      _restoreAfterModal();
      _schedulePendingCoachIfNeeded();
    }
  }

  Future<void> _removeAndClose() async {
    await ref.read(learningPlansProvider.notifier).deletePlan(widget.piece.id);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _enterFullscreen(Size screenSize) {
    unawaited(setFullscreenSystemUiMode(fullscreen: true));
    setState(() {
      _isFullscreen = true;
      _quarterTurns ??= defaultFullscreenQuarterTurns(screenSize);
    });
  }

  void _exitFullscreen() {
    unawaited(setFullscreenSystemUiMode(fullscreen: false));
    setState(() => _isFullscreen = false);
  }
}
