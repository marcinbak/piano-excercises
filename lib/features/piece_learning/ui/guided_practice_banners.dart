import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Starts section-scoped audio/MIDI playback for [section] and [handMode].
void startGuidedSectionPlayback(
  Score score,
  HandMode handMode,
  LearningSection? section,
  ScorePlaybackController playbackController,
) {
  playbackController.playScore(
    score,
    options: ScorePlaybackOptions(
      includeTreble: handMode != HandMode.left,
      includeBass: handMode != HandMode.right,
      startMeasureIndex: section?.startMeasureIndex,
      endMeasureIndex: section?.endMeasureIndex,
    ),
    loop: section != null,
  );
}

/// Resolves the 1-based written measure number at the active practice cursor.
int currentGuidedMeasureNumber(
  Score? score,
  PracticeSessionState? practiceState,
) {
  final ordinal = practiceState?.activeSliceOrdinal;
  if (score == null || ordinal == null || ordinal >= score.slices.length) {
    return 0;
  }
  return score.slices[ordinal].measureNumber;
}

/// Reserved-height loading, error fallback, and practice body area for [GuidedPracticeScreen].
class GuidedScoreArea extends StatelessWidget {
  const GuidedScoreArea({
    super.key,
    required this.sessionState,
    required this.practiceState,
    required this.practiceController,
    required this.playbackSliceIndex,
    required this.onRetry,
    required this.onStopPlayback,
    required this.isCompact,
  });

  final LearningSessionState sessionState;
  final PracticeSessionState? practiceState;
  final PiecePracticeController? practiceController;
  final int? playbackSliceIndex;
  final VoidCallback onRetry;
  final VoidCallback onStopPlayback;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    if (sessionState.isLoading) {
      return Padding(
        padding: EdgeInsets.all(isCompact ? 6 : 12),
        child: Container(
          key: const ValueKey<String>('learning_loading_viewport'),
          decoration: BoxDecoration(
            color: tokens.scoreSurface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: tokens.borderSubtle.withValues(alpha: 0.32),
            ),
          ),
          alignment: Alignment.topCenter,
          child: const ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(AppRadii.card),
            ),
            child: LinearProgressIndicator(
              key: ValueKey<String>('learning_loading_indicator'),
            ),
          ),
        ),
      );
    }
    if (sessionState.loadError != null ||
        sessionState.activeScore == null ||
        practiceState == null ||
        practiceController == null) {
      return Center(
        key: const ValueKey<String>('learning_error_viewport'),
        child: Text(
          'Unable to display score.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: tokens.textMuted),
        ),
      );
    }
    return PiecePracticeBody(
      asyncScore: AsyncData<Score>(sessionState.activeScore!),
      handMode: LearningStageMapper.toHandMode(sessionState.activeHandScope),
      sessionState: practiceState,
      config: PiecePracticeBodyConfig(
        isCompactHeight: isCompact,
        onRetry: onRetry,
        controller: practiceController,
        playbackSliceIndex: playbackSliceIndex,
        onStopPlayback: onStopPlayback,
      ),
    );
  }
}

/// Error-tinted banner preserving screen context with Retry and Remove actions.
class GuidedErrorBanner extends StatelessWidget {
  const GuidedErrorBanner({
    super.key,
    required this.error,
    required this.onRetry,
    required this.onRemove,
  });

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: Container(
        key: const ValueKey<String>('learning_error_banner'),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: tokens.error.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: tokens.error),
        ),
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.error_outline_rounded,
                  color: tokens.error,
                  size: 18,
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    'Could not load score: $error',
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: tokens.error),
                  ),
                ),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextButton(
                  key: const ValueKey<String>('learning_error_retry_button'),
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
                TextButton(
                  key: const ValueKey<String>('learning_error_remove_button'),
                  onPressed: onRemove,
                  child: const Text('Remove from Learn'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Warning-tinted banner shown on mid-run BLE-MIDI disconnect (`[AC-6]`).
class GuidedMidiDisconnectBanner extends StatelessWidget {
  const GuidedMidiDisconnectBanner({super.key, required this.onReconnect});

  final VoidCallback onReconnect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: Container(
        key: const ValueKey<String>('learning_midi_disconnect_banner'),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: tokens.warning.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: tokens.warning),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              Icons.bluetooth_disabled_rounded,
              color: tokens.warning,
              size: 18,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'BLE-MIDI disconnected — practice & timers paused',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: tokens.warning),
              ),
            ),
            TextButton(
              key: const ValueKey<String>('learning_midi_reconnect_button'),
              onPressed: onReconnect,
              child: const Text('Reconnect'),
            ),
          ],
        ),
      ),
    );
  }
}
