import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplifier.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_score_providers.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_simplification_provider.dart';
import 'package:piano_exercises/features/piece_practice/state/tempo_practice_controller.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_practice_body.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_fullscreen_view.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_header_bar.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_header_strip.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_playback_controls.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_sheet_actions.dart';
import 'package:piano_exercises/features/piece_practice/ui/tempo_mode_controls.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:smufl_notation/smufl_notation.dart';

/// Interactive SMuFL grand-staff Wait-Mode practice screen for a catalog [Piece].
class PieceScoreScreen extends ConsumerStatefulWidget {
  const PieceScoreScreen({
    super.key,
    required this.piece,
    this.initialVariant,
    this.initialScore,
    this.wrongNoteOverlays = const <WrongNoteOverlay>[],
    this.onEditVariant,
  });

  final Piece piece;
  final ScoreVariant? initialVariant;
  final Score? initialScore;
  final List<WrongNoteOverlay> wrongNoteOverlays;
  final Future<void> Function(Piece piece, ScoreVariant variant)? onEditVariant;

  @override
  ConsumerState<PieceScoreScreen> createState() => _PieceScoreScreenState();
}

class _PieceScoreScreenState extends ConsumerState<PieceScoreScreen> {
  static int _nextRouteId = 1;

  late final int _routeId = _nextRouteId++;
  late final ScorePlaybackSessionId _playbackId = ScorePlaybackSessionId(
    'practice_route_$_routeId',
  );
  late ScoreVariant _selectedVariant;
  late final PieceScoreSheetActions _sheetActions = PieceScoreSheetActions(
    routeId: _routeId,
    playbackId: _playbackId,
  );
  PieceScoreFullscreenState _fullscreen = const PieceScoreFullscreenState();
  Score? _cachedSourceScore;
  ScoreSimplificationOptions? _cachedSimplification;
  Score? _cachedSimplifiedScore;

  @override
  void initState() {
    super.initState();
    _selectedVariant = matchPieceScoreVariant(
      widget.piece,
      widget.initialVariant?.id,
    );
  }

  @override
  void didUpdateWidget(covariant PieceScoreScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.piece.id != widget.piece.id) {
      _selectedVariant = matchPieceScoreVariant(
        widget.piece,
        widget.initialVariant?.id,
        fallback: _selectedVariant,
      );
    }
  }

  @override
  void dispose() {
    if (_fullscreen.isFullscreen) {
      unawaited(setFullscreenSystemUiMode(fullscreen: false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effectivePiece =
        ref.watch(livePieceProvider(widget.piece.id)).value ?? widget.piece;
    final activeVariant = matchPieceScoreVariant(
      effectivePiece,
      _selectedVariant.id,
      fallback: _selectedVariant,
    );
    final initialId = matchPieceScoreVariant(
      effectivePiece,
      widget.initialVariant?.id,
      fallback: _selectedVariant,
    ).id;
    final simplification = ref.watch(practiceSimplificationProvider(_routeId));
    final rawAsyncScore =
        (widget.initialScore != null && activeVariant.id == initialId)
        ? AsyncData<Score>(widget.initialScore!)
        : ref
              .watch(variantScoreProvider(activeVariant))
              .whenData((parsed) => parsed.score);
    final rawLoadedScore = rawAsyncScore.value;
    final asyncScore = rawAsyncScore.whenData(
      (score) => _resolveSimplifiedScore(score, simplification),
    );
    final loadedScore = asyncScore.value;
    final isSimplified =
        rawLoadedScore != null && simplification.modifiesScore(rawLoadedScore);
    final screenSize = MediaQuery.sizeOf(context);
    final isCompactHeight = screenSize.height < 480;
    final session = watchPiecePracticeSession(
      ref,
      activeVariant: activeVariant,
      loadedScore: loadedScore,
      routeId: _routeId,
    );
    final tempo = watchTempoPracticeSession(
      ref,
      activeVariant: activeVariant,
      loadedScore: loadedScore,
      routeId: _routeId,
    );
    listenPieceScorePlaybackSync(
      ref,
      routeId: _routeId,
      playbackId: _playbackId,
      tempoKey: tempo.key,
    );
    final playbackState = ref.watch(
      scorePlaybackControllerProvider(_playbackId),
    );
    final playbackController = ref.read(
      scorePlaybackControllerProvider(_playbackId).notifier,
    );
    final canStartPlayback = ref.watch(canStartScorePlaybackProvider);
    final playback = buildPieceScorePlaybackBinding(
      loadedScore: loadedScore,
      handMode: session.handMode,
      sessionState: session.state,
      playbackState: playbackState,
      playbackController: playbackController,
    );
    final tempoState = tempo.state;
    final tempoController = tempo.controller;
    final practiceBody = PiecePracticeBody(
      asyncScore: asyncScore,
      handMode: session.handMode,
      sessionState: session.state,
      config: PiecePracticeBodyConfig(
        isCompactHeight: _fullscreen.isFullscreen || isCompactHeight,
        onRetry: () => ref.invalidate(variantScoreProvider(activeVariant)),
        controller: session.controller,
        playbackSliceIndex: playback?.playbackSliceIndex,
        onStopPlayback: playbackController.stop,
        staticWrongOverlays: widget.wrongNoteOverlays,
        isTempoMode: tempoState?.isEnabled ?? false,
        tempoActiveSliceIndex: tempoState?.activeSliceIndex,
        sliceHitGrades: tempoState?.sliceHitGrades ?? const {},
        tempoWrongSliceIndex: tempoState?.wrongOverlaySliceIndex,
        tempoWrongPlayedNotes: tempoState?.wrongPlayedNotes ?? const [],
        countInBeatLabel: tempoState?.countInBeatLabel,
        tempoCompleted: tempoState?.isCompleted ?? false,
        tempoSummaryText: _formatTempoSummary(tempoState),
        onRestartTempo: tempoController?.startRun,
      ),
    );

    return PopScope(
      canPop: !_fullscreen.isFullscreen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _fullscreen.isFullscreen) {
          setState(() => _fullscreen = _fullscreen.exit());
        }
      },
      child: Scaffold(
        appBar: _fullscreen.isFullscreen
            ? null
            : PieceScoreAppBar(
                title: effectivePiece.title,
                isCompactHeight: isCompactHeight,
                isSimplified: isSimplified,
                onOpenSimplify: rawLoadedScore == null
                    ? null
                    : () => unawaited(
                        _sheetActions.openSimplifySheet(
                          context: context,
                          ref: ref,
                          piece: effectivePiece,
                          variant: activeVariant,
                          sourceScore: rawLoadedScore,
                          canSaveVariant: widget.initialScore == null,
                          isMounted: () => mounted,
                          onVariantSaved: (saved) =>
                              setState(() => _selectedVariant = saved),
                        ),
                      ),
                onEditArrangement:
                    (widget.onEditVariant != null &&
                        widget.initialScore == null)
                    ? () => unawaited(
                        _sheetActions.openEditor(
                          ref: ref,
                          piece: effectivePiece,
                          variant: activeVariant,
                          onEditVariant: widget.onEditVariant!,
                          isMounted: () => mounted,
                        ),
                      )
                    : null,
                onEnterFullscreen: asyncScore.hasValue
                    ? () => setState(
                        () => _fullscreen = _fullscreen.enter(screenSize),
                      )
                    : null,
                onBeforeModal: () => _sheetActions.pauseBeforeModal(ref),
                onAfterModal: () =>
                    _sheetActions.restoreAfterModal(ref, isMounted: mounted),
              ),
        body: SafeArea(
          child: _fullscreen.isFullscreen
              ? PieceScoreFullscreenView(
                  quarterTurns: _fullscreen.effectiveQuarterTurns(screenSize),
                  isPlaying: playback?.isPlaying ?? false,
                  onTogglePlayback: playback?.fullscreenToggle(
                    canStartPlayback: canStartPlayback,
                  ),
                  onRotateQuarterTurn: () => setState(
                    () =>
                        _fullscreen = _fullscreen.rotateQuarterTurn(screenSize),
                  ),
                  onExitFullscreen: () =>
                      setState(() => _fullscreen = _fullscreen.exit()),
                  child: practiceBody,
                )
              : LayoutBuilder(
                  builder: (_, constraints) => PieceScoreNormalBody(
                    data: PiecePracticeScreenData(
                      effectivePiece: effectivePiece,
                      activeVariant: activeVariant,
                      asyncScore: asyncScore,
                      isCompactHeight: isCompactHeight,
                      maxHeight: constraints.maxHeight,
                    ),
                    variantControl: PieceScoreVariantControl(
                      selectedVariant: activeVariant,
                      onSelectVariant: _selectVariant,
                    ),
                    handControl: PieceScoreHandControl(
                      handMode: session.handMode,
                      onSelectHandMode: (mode) {
                        playbackController.stop();
                        ref
                            .read(practiceHandModeProvider.notifier)
                            .setMode(mode);
                      },
                    ),
                    cursor: adaptCursorForTempoMode(
                      base: buildPieceScoreCursorOrNull(
                        loadedScore: loadedScore,
                        handMode: session.handMode,
                        sessionState: session.state,
                        controller: session.controller,
                        onStopPlayback: playbackController.stop,
                        onOpenLoopSheet:
                            (loadedScore == null ||
                                loadedScore.measures.isEmpty ||
                                session.state == null ||
                                session.controller == null)
                            ? null
                            : () => unawaited(
                                _sheetActions.openLoopSheet(
                                  context: context,
                                  ref: ref,
                                  score: loadedScore,
                                  sessionState: session.state!,
                                  controller: session.controller!,
                                  tempoController: tempoController,
                                  isMounted: () => mounted,
                                ),
                              ),
                      ),
                      tempoState: tempoState,
                      tempoController: tempoController,
                      waitController: session.controller,
                    ),
                    tempoControls:
                        (tempoState == null || tempoController == null)
                        ? null
                        : TempoModeControls(
                            isTempoMode: tempoState.isEnabled,
                            tolerance: tempoState.tolerance,
                            speedPercent: tempoState.speedPercent,
                            countInBeatLabel: tempoState.countInBeatLabel,
                            effectiveBpm: tempoState.effectiveBpm,
                            isPaused: tempoState.isPaused,
                            isCompact: isCompactHeight,
                            onModeChanged: (enabled) {
                              playbackController.stop();
                              if (enabled) {
                                tempoController.configure(
                                  loopRange: session.state?.loopRange,
                                  updateLoopRange: true,
                                );
                              }
                              tempoController.setEnabled(enabled);
                            },
                            onToleranceChanged: tempoController.setTolerance,
                            onSpeedPercentChanged:
                                tempoController.setSpeedPercent,
                            onRestartTempo: tempoController.startRun,
                          ),
                    playbackControls: playback == null
                        ? null
                        : ScorePlaybackControls(
                            keyPrefix: 'score',
                            isPlaying: playback.isPlaying,
                            hasPlayableNotes: playback.hasPlayableNotes,
                            onPlay: playback.onPlay,
                            onStop: playback.onStop,
                          ),
                    practiceBody: practiceBody,
                  ),
                ),
        ),
      ),
    );
  }

  Score _resolveSimplifiedScore(
    Score source,
    ScoreSimplificationOptions options,
  ) {
    // Keep object identity stable across rebuilds for PracticeSessionKey equality.
    if (identical(_cachedSourceScore, source) &&
        _cachedSimplification == options &&
        _cachedSimplifiedScore != null) {
      return _cachedSimplifiedScore!;
    }
    final simplified = ScoreSimplifier.apply(source, options);
    _cachedSourceScore = source;
    _cachedSimplification = options;
    _cachedSimplifiedScore = simplified;
    return simplified;
  }

  void _selectVariant(ScoreVariant variant) {
    if (variant.id != _selectedVariant.id) {
      ref.read(scorePlaybackControllerProvider(_playbackId).notifier).stop();
      ref.read(practiceSimplificationProvider(_routeId).notifier).reset();
      setState(() => _selectedVariant = variant);
    }
  }

  static String? _formatTempoSummary(TempoPracticeState? state) {
    final summary = state?.lastSummary;
    if (summary == null) {
      return null;
    }
    return '${summary.onTimeCount} on time \u00b7 '
        '${summary.offBeatCount} off beat \u00b7 '
        '${summary.missedCount} missed';
  }
}
