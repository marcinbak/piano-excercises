import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplifier.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_practice_controller.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_score_providers.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_simplification_provider.dart';
import 'package:piano_exercises/features/piece_practice/state/practice_session_state.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_practice_body.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_fullscreen_view.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_header_bar.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_header_strip.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_playback_controls.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_simplify_sheet.dart';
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
  int _modalPauseDepth = 0;
  bool _wasExternallyPausedBeforeModal = false;
  bool _isOpeningLoopSheet = false;
  bool _isOpeningSimplifySheet = false;
  bool _isOpeningEditor = false;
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
    listenPieceScorePlaybackSync(
      ref,
      routeId: _routeId,
      playbackId: _playbackId,
    );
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
                        _openSimplifySheet(
                          effectivePiece,
                          activeVariant,
                          rawLoadedScore,
                        ),
                      ),
                onEditArrangement:
                    (widget.onEditVariant != null &&
                        widget.initialScore == null)
                    ? () =>
                          unawaited(_openEditor(effectivePiece, activeVariant))
                    : null,
                onEnterFullscreen: asyncScore.hasValue
                    ? () => setState(
                        () => _fullscreen = _fullscreen.enter(screenSize),
                      )
                    : null,
                onBeforeModal: _pauseBeforeModal,
                onAfterModal: _restoreAfterModal,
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
                    cursor: buildPieceScoreCursorOrNull(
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
                              _openLoopSheet(
                                loadedScore,
                                session.state!,
                                session.controller!,
                              ),
                            ),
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

  void _pauseBeforeModal() {
    ref.read(scorePlaybackControllerProvider(_playbackId).notifier).stop();
    if (_modalPauseDepth == 0) {
      _wasExternallyPausedBeforeModal = ref.read(
        practiceRoutePausedProvider(_routeId),
      );
      ref.read(practiceRoutePausedProvider(_routeId).notifier).setPaused(true);
    }
    _modalPauseDepth += 1;
  }

  void _restoreAfterModal() {
    if (_modalPauseDepth > 0) {
      _modalPauseDepth -= 1;
    }
    if (!mounted || _modalPauseDepth > 0 || _wasExternallyPausedBeforeModal) {
      return;
    }
    ref.read(practiceRoutePausedProvider(_routeId).notifier).setPaused(false);
  }

  Future<void> _openLoopSheet(
    Score score,
    PracticeSessionState sessionState,
    PiecePracticeController controller,
  ) async {
    if (_isOpeningLoopSheet) {
      return;
    }
    _isOpeningLoopSheet = true;
    try {
      await presentPieceMeasureLoopSheet(
        context: context,
        score: score,
        sessionState: sessionState,
        controller: controller,
        onBeforeModal: _pauseBeforeModal,
        onAfterModal: _restoreAfterModal,
      );
    } finally {
      _isOpeningLoopSheet = false;
    }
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

  Future<void> _openSimplifySheet(
    Piece piece,
    ScoreVariant variant,
    Score sourceScore,
  ) async {
    if (_isOpeningSimplifySheet) {
      return;
    }
    _isOpeningSimplifySheet = true;
    _pauseBeforeModal();
    try {
      final result = await PieceSimplifySheet.show(
        context,
        sourceScore: sourceScore,
        sourceVariant: variant,
        initialOptions: ref.read(practiceSimplificationProvider(_routeId)),
        canSaveVariant: widget.initialScore == null,
      );
      if (!mounted || result == null) {
        return;
      }
      switch (result) {
        case PieceSimplifyApply(:final options):
          ref
              .read(scorePlaybackControllerProvider(_playbackId).notifier)
              .stop();
          ref
              .read(practiceSimplificationProvider(_routeId).notifier)
              .setOptions(options);
        case PieceSimplifySaveVariant(
          :final options,
          :final difficultyTier,
          :final label,
        ):
          await _saveSimplifiedVariant(
            piece: piece,
            sourceScore: sourceScore,
            options: options,
            difficultyTier: difficultyTier,
            label: label,
          );
      }
    } finally {
      _isOpeningSimplifySheet = false;
      _restoreAfterModal();
    }
  }

  Future<void> _saveSimplifiedVariant({
    required Piece piece,
    required Score sourceScore,
    required ScoreSimplificationOptions options,
    required DifficultyTier difficultyTier,
    required String label,
  }) async {
    final simplified = ScoreSimplifier.apply(sourceScore, options);
    final existingIds = piece.variants.map((v) => v.id).toSet();
    final updated = await ref
        .read(catalogControllerProvider.notifier)
        .saveScoreAsVariant(
          pieceId: piece.id,
          score: simplified,
          difficultyTier: difficultyTier,
          variantLabel: label,
        );
    if (!mounted) {
      return;
    }
    if (updated == null) {
      final message =
          ref.read(catalogErrorProvider) ?? 'Could not save arrangement.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    Piece? refreshedPiece;
    try {
      refreshedPiece = await ref.refresh(livePieceProvider(piece.id).future);
    } catch (_) {
      if (!mounted) {
        return;
      }
      refreshedPiece = updated;
    }
    if (!mounted) {
      return;
    }
    ScoreVariant? saved;
    for (final candidate in (refreshedPiece ?? updated).variants) {
      if (!existingIds.contains(candidate.id)) {
        saved = candidate;
        break;
      }
    }
    ref.read(scorePlaybackControllerProvider(_playbackId).notifier).stop();
    ref.read(practiceSimplificationProvider(_routeId).notifier).reset();
    if (saved != null) {
      final nextVariant = saved;
      setState(() => _selectedVariant = nextVariant);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved "$label"')));
  }

  Future<void> _openEditor(Piece piece, ScoreVariant variant) async {
    if (_isOpeningEditor || widget.onEditVariant == null) {
      return;
    }
    _isOpeningEditor = true;
    _pauseBeforeModal();
    try {
      await widget.onEditVariant!(piece, variant);
    } finally {
      _isOpeningEditor = false;
      _restoreAfterModal();
    }
  }
}
