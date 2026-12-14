import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_practice_navigator.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_practice_controller.dart';
import 'package:piano_exercises/features/piece_practice/state/practice_session_state.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_practice_status_banner.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_header_bar.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_viewport.dart';
import 'package:piano_exercises/features/piece_practice/ui/score_notation_mapper.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';
import 'package:smufl_notation/smufl_notation.dart';

/// Snapshot passed from [PieceScoreScreen] to body and header helpers.
final class PiecePracticeScreenData {
  const PiecePracticeScreenData({
    required this.effectivePiece,
    required this.activeVariant,
    required this.asyncScore,
    required this.isCompactHeight,
    required this.maxHeight,
  });

  final Piece effectivePiece;
  final ScoreVariant activeVariant;
  final AsyncValue<Score> asyncScore;
  final bool isCompactHeight;
  final double maxHeight;
}

/// Callbacks and static overlays for [PiecePracticeBody].
final class PiecePracticeBodyConfig {
  const PiecePracticeBodyConfig({
    required this.isCompactHeight,
    required this.onRetry,
    this.controller,
    this.playbackSliceIndex,
    this.onStopPlayback,
    this.staticWrongOverlays = const <WrongNoteOverlay>[],
    this.isTempoMode = false,
    this.tempoActiveSliceIndex,
    this.sliceHitGrades = const <int, TimingHitGrade>{},
    this.tempoWrongSliceIndex,
    this.tempoWrongPlayedNotes = const <StaffNote>[],
    this.countInBeatLabel,
    this.tempoCompleted = false,
    this.tempoSummaryText,
    this.onRestartTempo,
  });

  final bool isCompactHeight;
  final VoidCallback onRetry;
  final PiecePracticeController? controller;
  final int? playbackSliceIndex;
  final VoidCallback? onStopPlayback;
  final List<WrongNoteOverlay> staticWrongOverlays;
  final bool isTempoMode;
  final int? tempoActiveSliceIndex;
  final Map<int, TimingHitGrade> sliceHitGrades;
  final int? tempoWrongSliceIndex;
  final List<StaffNote> tempoWrongPlayedNotes;
  final String? countInBeatLabel;
  final bool tempoCompleted;
  final String? tempoSummaryText;
  final VoidCallback? onRestartTempo;
}

/// Renders loading, retry error, status banner, and interactive score viewport.
class PiecePracticeBody extends StatelessWidget {
  const PiecePracticeBody({
    super.key,
    required this.asyncScore,
    required this.handMode,
    required this.sessionState,
    required this.config,
  });

  final AsyncValue<Score> asyncScore;
  final HandMode handMode;
  final PracticeSessionState? sessionState;
  final PiecePracticeBodyConfig config;

  @override
  Widget build(BuildContext context) {
    return asyncScore.when(
      loading: () => const Center(
        child: CircularProgressIndicator(
          key: ValueKey<String>('score_loading_indicator'),
        ),
      ),
      error: (error, _) =>
          _ScoreErrorView(error: error, onRetry: config.onRetry),
      data: (score) => _buildLoaded(score, sessionState!, config.controller!),
    );
  }

  Widget _buildLoaded(
    Score score,
    PracticeSessionState activeSession,
    PiecePracticeController controller,
  ) {
    final activeOrdinal = activeSession.activeSliceOrdinal;
    final practiceSliceIndex =
        (activeOrdinal != null &&
            activeOrdinal >= 0 &&
            activeOrdinal < score.slices.length)
        ? score.slices[activeOrdinal].sliceIndex
        : null;
    final isPlayingBack = config.playbackSliceIndex != null;
    final activeSliceIndex =
        config.playbackSliceIndex ??
        (config.isTempoMode
            ? config.tempoActiveSliceIndex
            : practiceSliceIndex);
    final wrongSliceIdx = config.isTempoMode
        ? config.tempoWrongSliceIndex
        : practiceSliceIndex;
    final activeWrongNotes = config.isTempoMode
        ? config.tempoWrongPlayedNotes
        : activeSession.wrongPlayedNotes;
    final wrongOverlays = <WrongNoteOverlay>[
      ...config.staticWrongOverlays,
      if (!isPlayingBack &&
          wrongSliceIdx != null &&
          activeWrongNotes.isNotEmpty)
        ...ScoreNotationMapper.mapWrongNoteOverlays(
          sliceIndex: wrongSliceIdx,
          wrongNotes: activeWrongNotes,
          activeKeySignature: ScorePracticeNavigator.activeKeySignatureAtSlice(
            score,
            wrongSliceIdx,
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!config.isTempoMode)
          PiecePracticeStatusBanner(
            status: activeSession.status,
            onRestart: () {
              config.onStopPlayback?.call();
              controller.restart();
            },
            isCompact: config.isCompactHeight,
          )
        else if (config.tempoCompleted && config.onRestartTempo != null)
          _TempoCompletionBanner(
            summaryText: config.tempoSummaryText ?? 'Tempo run complete!',
            onRestart: config.onRestartTempo!,
            isCompact: config.isCompactHeight,
          ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.all(config.isCompactHeight ? 6 : 12),
            child: PieceScoreViewport(
              score: score,
              activeSliceIndex: activeSliceIndex,
              matchedSliceIndex:
                  (!isPlayingBack &&
                      !config.isTempoMode &&
                      activeSession.isShowingCorrect)
                  ? practiceSliceIndex
                  : null,
              handMode: handMode,
              wrongNoteOverlays: wrongOverlays,
              sliceHitGrades: config.isTempoMode
                  ? ScoreNotationMapper.mapHitGrades(config.sliceHitGrades)
                  : const <int, SliceHitGrade>{},
              countInBeatLabel: (!isPlayingBack && config.isTempoMode)
                  ? config.countInBeatLabel
                  : null,
              onSliceTapped: config.isTempoMode
                  ? null
                  : (tappedSliceIndex) {
                      config.onStopPlayback?.call();
                      _onSliceTapped(score, controller, tappedSliceIndex);
                    },
            ),
          ),
        ),
      ],
    );
  }

  static void _onSliceTapped(
    Score score,
    PiecePracticeController controller,
    int tappedSliceIndex,
  ) {
    final slices = score.slices;
    if (slices.isEmpty) {
      return;
    }
    final ordinal =
        (tappedSliceIndex >= 0 &&
            tappedSliceIndex < slices.length &&
            slices[tappedSliceIndex].sliceIndex == tappedSliceIndex)
        ? tappedSliceIndex
        : slices.indexWhere((slice) => slice.sliceIndex == tappedSliceIndex);
    if (ordinal >= 0) {
      controller.seekToSlice(ordinal);
    }
  }
}

/// Builds [PieceScoreCursorBarData] for the active [Score] and practice session.
PieceScoreCursorBarData buildPieceScoreCursorBarData({
  required Score score,
  required HandMode handMode,
  required PracticeSessionState sessionState,
  required PiecePracticeController controller,
  required VoidCallback? onOpenLoopSheet,
  VoidCallback? onStopPlayback,
}) {
  final activeOrdinal = sessionState.activeSliceOrdinal;
  final loopRange = sessionState.loopRange;
  final currentMeasure = (activeOrdinal == null || score.slices.isEmpty)
      ? 0
      : score.slices[activeOrdinal].measureNumber;
  final firstPlayable = ScorePracticeNavigator.firstPlayableOrdinal(
    score,
    handMode,
    loopRange: loopRange,
  );
  final canPrev =
      activeOrdinal != null &&
      ScorePracticeNavigator.previousPlayableOrdinal(
            score,
            activeOrdinal,
            handMode,
            loopRange: loopRange,
          ) !=
          null;
  final canNext =
      activeOrdinal != null &&
      ScorePracticeNavigator.nextPlayableOrdinal(
            score,
            activeOrdinal,
            handMode,
            loopRange: loopRange,
          ) !=
          null;
  final canReset =
      firstPlayable != null &&
      (activeOrdinal != firstPlayable ||
          sessionState.status != PracticeSessionStatus.active ||
          sessionState.wrongPlayedNotes.isNotEmpty ||
          sessionState.completedSlicesCount > 0);

  return PieceScoreCursorBarData(
    measureNumber: currentMeasure,
    measureCount: score.measures.length,
    stepControls: PieceScoreStepControls(
      onPrevSlice: canPrev
          ? () {
              onStopPlayback?.call();
              controller.stepPrevious();
            }
          : null,
      onNextSlice: canNext
          ? () {
              onStopPlayback?.call();
              controller.stepNext();
            }
          : null,
      onResetSlice: canReset
          ? () {
              onStopPlayback?.call();
              controller.restart();
            }
          : null,
    ),
    loopControls: PieceScoreLoopControls(
      loopLabel: loopRange?.formatLabel(score.measures),
      onOpenLoopSheet: onOpenLoopSheet,
      onClearLoop: loopRange != null
          ? () {
              onStopPlayback?.call();
              controller.setLoopRange(null);
            }
          : null,
    ),
  );
}

class _TempoCompletionBanner extends StatelessWidget {
  const _TempoCompletionBanner({
    required this.summaryText,
    required this.onRestart,
    required this.isCompact,
  });

  final String summaryText;
  final VoidCallback onRestart;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        isCompact ? AppSpacing.xs + 2 : AppSpacing.md,
        isCompact ? AppSpacing.xs : AppSpacing.sm,
        isCompact ? AppSpacing.xs + 2 : AppSpacing.md,
        0,
      ),
      child: Container(
        key: const ValueKey<String>('practice_tempo_completed_banner'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: tokens.success.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: tokens.success.withValues(alpha: 0.45)),
        ),
        child: Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(Icons.speed_rounded, size: 18, color: tokens.success),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    summaryText,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: tokens.success),
                  ),
                ),
              ],
            ),
            FilledButton.icon(
              key: const ValueKey<String>('practice_tempo_play_again_button'),
              onPressed: onRestart,
              icon: const Icon(Icons.replay_rounded, size: 18),
              label: const Text('Play Again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreErrorView extends StatelessWidget {
  const _ScoreErrorView({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      key: const ValueKey<String>('score_error_view'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 40),
            const SizedBox(height: 12),
            Text('Could not load score: $error', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey<String>('score_retry_button'),
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
