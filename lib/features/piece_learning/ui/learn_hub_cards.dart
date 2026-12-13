import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_hub_formatters.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_progress_beads.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Uppercase section header matching Midnight Conservatory hub hierarchy.
class LearnSectionHeading extends StatelessWidget {
  const LearnSectionHeading({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: tokens.textMuted, letterSpacing: 0.9),
    );
  }
}

/// Top hero card resuming the most recently practiced piece in `LearnHubScreen`.
class ContinueLearningHeroCard extends StatelessWidget {
  const ContinueLearningHeroCard({
    super.key,
    required this.snapshot,
    required this.piece,
    required this.enabled,
    required this.onContinue,
  });

  final LearningPlanSnapshot snapshot;
  final Piece piece;
  final bool enabled;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final plan = snapshot.plan;
    final masteredCount = snapshot.totalMasteredSections;
    final weakLabel = formatWeakRangeLabel(plan);

    return Container(
      key: const ValueKey<String>('learn-continue-card'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.accentPrimary.withValues(alpha: 0.45)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onContinue : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'CONTINUE LEARNING',
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.accentPrimary,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            piece.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.icon(
                      key: const ValueKey<String>('learn-continue-button'),
                      onPressed: enabled ? onContinue : null,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Continue'),
                    ),
                  ],
                ),
                if (piece.artist.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    piece.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textMuted,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    LearnProgressBeads(
                      completedCount: masteredCount,
                      totalCount: masteredCount > 6 ? masteredCount : 6,
                      beadSize: 10,
                      spacing: 7,
                    ),
                    Text(
                      formatActivePositionSummary(plan),
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                    if (weakLabel != null)
                      LearnWeakSpotBadge(label: weakLabel, tokens: tokens),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Row card for an active learned piece with mastery beads and reset/remove actions.
class ActiveLearningPieceCard extends StatelessWidget {
  const ActiveLearningPieceCard({
    super.key,
    required this.snapshot,
    required this.piece,
    required this.enabled,
    required this.onOpen,
    required this.onReset,
    required this.onRemove,
  });

  final LearningPlanSnapshot snapshot;
  final Piece piece;
  final bool enabled;
  final VoidCallback onOpen;
  final VoidCallback onReset;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final plan = snapshot.plan;
    final masteredCount = snapshot.totalMasteredSections;
    final weakLabel = formatWeakRangeLabel(plan);

    return Container(
      key: ValueKey<String>('learn-piece-card-${piece.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.35)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onOpen : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md + 2,
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        piece.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleMedium?.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatActivePositionSummary(plan),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: AppSpacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: <Widget>[
                          LearnProgressBeads(
                            completedCount: masteredCount,
                            totalCount: masteredCount > 6 ? masteredCount : 6,
                          ),
                          Text(
                            '$masteredCount mastered',
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.textMuted,
                            ),
                          ),
                          if (weakLabel != null)
                            LearnWeakSpotBadge(
                              label: weakLabel,
                              tokens: tokens,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  key: ValueKey<String>('learn-piece-menu-${piece.id}'),
                  tooltip: 'Piece learning options',
                  onSelected: (value) {
                    if (value == 'reset') {
                      onReset();
                    } else if (value == 'remove') {
                      onRemove();
                    }
                  },
                  itemBuilder: (_) => const <PopupMenuEntry<String>>[
                    PopupMenuItem<String>(
                      value: 'reset',
                      child: Text('Reset Progress'),
                    ),
                    PopupMenuItem<String>(
                      value: 'remove',
                      child: Text('Remove from Learn'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
