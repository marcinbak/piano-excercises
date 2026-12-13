import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/drill/domain/drill_session.dart';
import 'package:piano_exercises/features/progression/progression.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Single-row scrollable chips for switching between curriculum Stages 1–4.
class DrillStageSelector extends StatelessWidget {
  const DrillStageSelector({
    super.key,
    required this.progression,
    required this.onSelectStage,
  });

  final ProgressionSnapshot progression;
  final ValueChanged<StageId> onSelectStage;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs + 2,
      children: <Widget>[
        for (final stage in ProgressionCatalog.stages)
          _buildStageChip(context, stage, tokens),
      ],
    );
  }

  Widget _buildStageChip(
    BuildContext context,
    ProgressionStage stage,
    AppSemanticColors tokens,
  ) {
    final isSelected = progression.activeStageId == stage.id;
    final isUnlocked = progression.isUnlocked(stage.id);
    return ChoiceChip(
      key: ValueKey<String>('drill-stage-chip-${stage.id.number}'),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      avatar: Icon(
        isUnlocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
        size: 16,
        color: isSelected
            ? tokens.accentPrimary
            : isUnlocked
            ? tokens.textMuted
            : tokens.textMuted.withValues(alpha: 0.55),
      ),
      side: BorderSide(
        color: isSelected
            ? tokens.accentPrimary.withValues(alpha: 0.65)
            : tokens.borderSubtle.withValues(alpha: 0.35),
      ),
      label: Text(
        '${stage.id.number}. ${stage.title}',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: isSelected ? tokens.accentPrimary : tokens.textPrimary,
        ),
      ),
      selected: isSelected,
      onSelected: (_) => onSelectStage(stage.id),
    );
  }
}

/// Midnight Conservatory momentum strip showing streak, accuracy ring, and mastery.
class DrillStatsBar extends StatelessWidget {
  const DrillStatsBar({
    super.key,
    required this.progression,
    required this.lastResult,
  });

  final ProgressionSnapshot progression;
  final DrillAttemptResult? lastResult;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final stage = progression.activeStage;
    final stats = progression.statsFor(stage.id);
    final criteria = progression.criteria;
    final accuracyPct = (stats.accuracy * 100).round();
    final reactionLabel = lastResult != null
        ? '${lastResult!.reactionTimeMs} ms'
        : '—';
    final isMastered = criteria.isSatisfiedBy(stats);
    final masteryProgress = (stats.attempts / criteria.minAttempts).clamp(
      0.0,
      1.0,
    );
    final nextStageNumber = stage.id.number < ProgressionCatalog.stages.length
        ? stage.id.number + 1
        : null;
    final masteryLabel = isMastered
        ? 'Mastered'
        : nextStageNumber != null
        ? '${stats.attempts}/${criteria.minAttempts} to Stage $nextStageNumber'
        : '${stats.attempts}/${criteria.minAttempts} attempts';

    return Container(
      key: const ValueKey<String>('drill-stats-bar'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Stage ${stage.id.number}: ${stage.title}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleMedium?.copyWith(fontSize: 16),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: tokens.elevated,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  reactionLabel,
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    fontFamily: AppFontFamilies.mono,
                    fontFamilyFallback: AppFontFamilies.monoFallback,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Row(
            children: <Widget>[
              _StreakIndicator(
                streak: stats.currentStreak,
                tokens: tokens,
                glowEnabled: stats.currentStreak >= 3 && !disableAnimations,
              ),
              const SizedBox(width: AppSpacing.md),
              _AccuracyRing(
                accuracy: stats.accuracy,
                accuracyPct: accuracyPct,
                meetsTarget:
                    stats.attempts > 0 &&
                    stats.accuracy >= criteria.minAccuracy,
                tokens: tokens,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            masteryLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelSmall?.copyWith(
                              color: isMastered
                                  ? tokens.success
                                  : tokens.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          'Best ${stats.bestStreak}',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.textMuted,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs + 2),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      child: LinearProgressIndicator(
                        value: masteryProgress,
                        minHeight: 5,
                        backgroundColor: tokens.elevated,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          isMastered ? tokens.success : tokens.accentPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StreakIndicator extends StatelessWidget {
  const _StreakIndicator({
    required this.streak,
    required this.tokens,
    required this.glowEnabled,
  });

  final int streak;
  final AppSemanticColors tokens;
  final bool glowEnabled;

  @override
  Widget build(BuildContext context) {
    final active = streak > 0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Container(
          decoration: glowEnabled
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: tokens.playheadGlow,
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ],
                )
              : null,
          child: Icon(
            Icons.local_fire_department_rounded,
            size: 20,
            color: active ? tokens.accentPrimary : tokens.textMuted,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
        Text(
          '$streak',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontFamily: AppFontFamilies.mono,
            fontFamilyFallback: AppFontFamilies.monoFallback,
            fontSize: 17,
            color: active ? tokens.textPrimary : tokens.textMuted,
          ),
        ),
      ],
    );
  }
}

class _AccuracyRing extends StatelessWidget {
  const _AccuracyRing({
    required this.accuracy,
    required this.accuracyPct,
    required this.meetsTarget,
    required this.tokens,
  });

  final double accuracy;
  final int accuracyPct;
  final bool meetsTarget;
  final AppSemanticColors tokens;

  @override
  Widget build(BuildContext context) {
    final ringColor = meetsTarget ? tokens.success : tokens.accentPrimary;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: accuracy.clamp(0.0, 1.0),
              strokeWidth: 3,
              backgroundColor: tokens.elevated,
              valueColor: AlwaysStoppedAnimation<Color>(ringColor),
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xs),
              child: Text(
                '$accuracyPct%',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Immediate right/wrong feedback strip reflecting [lastResult].
class DrillFeedbackBanner extends StatelessWidget {
  const DrillFeedbackBanner({super.key, required this.lastResult});

  final DrillAttemptResult? lastResult;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;
    final (message, icon, bg, border, fg) = _resolveFeedbackPresentation(
      tokens,
    );

    return Container(
      key: const ValueKey<String>('drill-feedback-banner'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm + 2,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: border),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }

  (String, IconData, Color, Color, Color) _resolveFeedbackPresentation(
    AppSemanticColors tokens,
  ) {
    final result = lastResult;
    return switch (result?.status) {
      null || DrillFeedbackStatus.idle => (
        'Play the note shown on the grand staff via BLE-MIDI.',
        Icons.piano_rounded,
        tokens.surface,
        tokens.borderSubtle.withValues(alpha: 0.35),
        tokens.textMuted,
      ),
      DrillFeedbackStatus.correct when result!.wasCleanFirstTry => (
        'Correct: ${result.targetNote.pitchName} (${result.reactionTimeMs} ms)',
        Icons.check_circle_rounded,
        tokens.success.withValues(alpha: 0.14),
        tokens.success.withValues(alpha: 0.45),
        tokens.success,
      ),
      DrillFeedbackStatus.correct => (
        'Cleared ${result!.targetNote.pitchName} — next note ready',
        Icons.check_circle_outline_rounded,
        tokens.accentPrimary.withValues(alpha: 0.14),
        tokens.accentPrimary.withValues(alpha: 0.45),
        tokens.accentPrimary,
      ),
      DrillFeedbackStatus.wrongSingleNote => (
        'Wrong note (${result!.playedNotes.single.name}) — target held, try again',
        Icons.error_outline_rounded,
        tokens.error.withValues(alpha: 0.14),
        tokens.error.withValues(alpha: 0.45),
        tokens.error,
      ),
      DrillFeedbackStatus.multipleNotesPlayed => (
        'Multiple notes played (${result!.playedNotes.map((n) => n.name).join(', ')}) — play a single key',
        Icons.warning_amber_rounded,
        tokens.error.withValues(alpha: 0.14),
        tokens.error.withValues(alpha: 0.45),
        tokens.error,
      ),
    };
  }
}
