import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_practice/state/practice_session_state.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact status banner rendered above the score viewport on completion or empty hand/range.
class PiecePracticeStatusBanner extends StatelessWidget {
  const PiecePracticeStatusBanner({
    super.key,
    required this.status,
    required this.onRestart,
    this.isCompact = false,
  });

  final PracticeSessionStatus status;
  final VoidCallback onRestart;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    if (status == PracticeSessionStatus.active) {
      return const SizedBox.shrink();
    }

    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final isCompleted = status == PracticeSessionStatus.completed;
    final accent = isCompleted ? tokens.success : tokens.accentPrimary;
    final padding = isCompact
        ? const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs + 2,
          )
        : const EdgeInsets.symmetric(
            horizontal: AppSpacing.md + 2,
            vertical: AppSpacing.sm + 2,
          );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isCompact ? AppSpacing.xs + 2 : AppSpacing.md,
        isCompact ? AppSpacing.xs : AppSpacing.sm,
        isCompact ? AppSpacing.xs + 2 : AppSpacing.md,
        0,
      ),
      child: Container(
        key: ValueKey<String>(
          isCompleted
              ? 'practice_completed_banner'
              : 'practice_no_playable_banner',
        ),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        padding: padding,
        child: Wrap(
          spacing: AppSpacing.md,
          runSpacing: AppSpacing.xs + 2,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  isCompleted
                      ? Icons.check_circle_rounded
                      : Icons.info_outline_rounded,
                  size: 18,
                  color: accent,
                ),
                const SizedBox(width: AppSpacing.sm),
                Flexible(
                  child: Text(
                    isCompleted ? 'Piece complete!' : 'No playable notes for selected hand or measure loop.',
                    style: textTheme.bodyMedium?.copyWith(color: accent),
                  ),
                ),
              ],
            ),
            if (isCompleted)
              FilledButton.icon(
                key: const ValueKey<String>('practice_play_again_button'),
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
