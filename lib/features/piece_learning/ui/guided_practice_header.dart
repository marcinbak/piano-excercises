import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact guided header showing active stage pill, section chips, hand/key toggles, and live metrics.
class GuidedPracticeHeader extends StatelessWidget {
  const GuidedPracticeHeader({
    super.key,
    required this.sessionState,
    required this.currentMeasureNumber,
    required this.isCompact,
    required this.onSelectSection,
    required this.onSelectHand,
    required this.onToggleWhiteKeys,
  });

  final LearningSessionState sessionState;
  final int currentMeasureNumber;
  final bool isCompact;
  final ValueChanged<LearningSection> onSelectSection;
  final ValueChanged<LearningHandScope> onSelectHand;
  final ValueChanged<bool> onToggleWhiteKeys;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final stage = sessionState.activeStage!;
    final section = sessionState.activeSection!;
    final snapshot = sessionState.snapshot!;
    final streak =
        snapshot
            .masteryFor(stage.variantId, stage.stageKey, section.sectionKey)
            ?.cleanPassStreak ??
        0;
    final measureCount = sessionState.activeScore?.measures.length ?? 0;

    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        isCompact ? AppSpacing.xs : AppSpacing.sm,
        AppSpacing.md,
        isCompact ? AppSpacing.xs : AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle.withValues(alpha: 0.28),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                key: const ValueKey<String>('learning_stage_pill'),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: tokens.accentPrimary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: tokens.accentPrimary.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  'Stage ${stage.orderIndex + 1}/${sessionState.stages.length} \u00b7 ${stage.title}',
                  style: textTheme.labelMedium?.copyWith(
                    color: tokens.accentPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: AppSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: tokens.elevated,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
                child: Text(
                  'Wait Mode',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ),
              Text(
                'M.$currentMeasureNumber/$measureCount \u00b7 Streak $streak/${AdaptiveCoach.requiredCleanPasses}',
                key: const ValueKey<String>('learning_live_metrics'),
                style: textTheme.labelMedium?.copyWith(
                  color: tokens.textPrimary,
                  fontFamily: AppFontFamilies.mono,
                  fontFamilyFallback: AppFontFamilies.monoFallback,
                ),
              ),
              if (sessionState.wrongNotesCount > 0 ||
                  sessionState.stallsCount > 0)
                Text(
                  '${sessionState.wrongNotesCount} err \u00b7 ${sessionState.stallsCount} stall',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.warning,
                    fontFamily: AppFontFamilies.mono,
                    fontFamilyFallback: AppFontFamilies.monoFallback,
                  ),
                ),
            ],
          ),
          SizedBox(height: isCompact ? AppSpacing.xs : AppSpacing.sm),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (final item in stage.sections) ...<Widget>[
                  ChoiceChip(
                    key: ValueKey<String>(
                      'learning_section_${item.sectionKey}',
                    ),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar:
                        snapshot.isSectionMastered(
                          stage.variantId,
                          stage.stageKey,
                          item.sectionKey,
                        )
                        ? Icon(
                            Icons.check_circle_rounded,
                            size: 15,
                            color: tokens.success,
                          )
                        : null,
                    label: Text(item.label),
                    selected: item.sectionKey == section.sectionKey,
                    onSelected: sessionState.isTransitioning
                        ? null
                        : (_) => onSelectSection(item),
                  ),
                  const SizedBox(width: AppSpacing.xs + 2),
                ],
                if (sessionState.canToggleWhiteKeys) ...<Widget>[
                  FilterChip(
                    key: const ValueKey<String>('learning_white_keys_chip'),
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: const Text('White Keys'),
                    selected: sessionState.whiteKeysEnabled,
                    onSelected: sessionState.isTransitioning
                        ? null
                        : onToggleWhiteKeys,
                  ),
                  const SizedBox(width: AppSpacing.xs + 2),
                ],
                if (sessionState.canSwitchHands)
                  for (final hand in LearningHandScope.values) ...<Widget>[
                    ChoiceChip(
                      key: ValueKey<String>('learning_hand_${hand.name}'),
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(hand.shortLabel),
                      selected: sessionState.activeHandScope == hand,
                      onSelected: sessionState.isTransitioning
                          ? null
                          : (_) => onSelectHand(hand),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                  ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
