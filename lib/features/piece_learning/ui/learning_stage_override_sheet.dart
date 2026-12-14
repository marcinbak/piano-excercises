import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_progress_beads.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// User selection returned from [LearningStageOverrideSheet].
sealed class LearningOverrideAction {
  const LearningOverrideAction();
}

final class LearningSelectStageAction extends LearningOverrideAction {
  const LearningSelectStageAction(this.stage);
  final LearningStage stage;
}

final class LearningSelectSectionAction extends LearningOverrideAction {
  const LearningSelectSectionAction(this.section);
  final LearningSection section;
}

final class LearningToggleWhiteKeysAction extends LearningOverrideAction {
  const LearningToggleWhiteKeysAction(this.enabled);
  final bool enabled;
}

final class LearningOpenCustomLoopAction extends LearningOverrideAction {
  const LearningOpenCustomLoopAction();
}

final class LearningResetProgressAction extends LearningOverrideAction {
  const LearningResetProgressAction();
}

/// Modal sheet allowing stage jumps, section overrides, White Keys toggle, and reset (`J5`).
class LearningStageOverrideSheet extends StatelessWidget {
  const LearningStageOverrideSheet({
    super.key,
    required this.stages,
    required this.activeStage,
    required this.activeSection,
    required this.snapshot,
    required this.canToggleWhiteKeys,
    required this.whiteKeysEnabled,
  });

  final List<LearningStage> stages;
  final LearningStage activeStage;
  final LearningSection activeSection;
  final LearningPlanSnapshot snapshot;
  final bool canToggleWhiteKeys;
  final bool whiteKeysEnabled;

  /// Presents stage & section overrides and resolves to the chosen [LearningOverrideAction].
  static Future<LearningOverrideAction?> show(
    BuildContext context, {
    required List<LearningStage> stages,
    required LearningStage activeStage,
    required LearningSection activeSection,
    required LearningPlanSnapshot snapshot,
    required bool canToggleWhiteKeys,
    required bool whiteKeysEnabled,
  }) {
    return showModalBottomSheet<LearningOverrideAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => LearningStageOverrideSheet(
        stages: stages,
        activeStage: activeStage,
        activeSection: activeSection,
        snapshot: snapshot,
        canToggleWhiteKeys: canToggleWhiteKeys,
        whiteKeysEnabled: whiteKeysEnabled,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          shrinkWrap: true,
          children: <Widget>[
            Text('Stages & Overrides', style: textTheme.titleLarge),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Jump to any stage or bar section without losing prior mastery.',
              style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
            ),
            if (canToggleWhiteKeys) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              SwitchListTile(
                key: const ValueKey<String>('learning_override_white_keys'),
                contentPadding: EdgeInsets.zero,
                title: const Text('White Keys (C / Am)'),
                subtitle: const Text('Transpose piece to zero sharps/flats'),
                value: whiteKeysEnabled,
                onChanged: (value) =>
                    Navigator.of(context)
                        .pop(LearningToggleWhiteKeysAction(value)),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'SECTIONS',
                  style: textTheme.labelSmall?.copyWith(
                    color: tokens.textMuted,
                    letterSpacing: 0.9,
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey<String>('learning_override_custom_loop'),
                  onPressed: () =>
                      Navigator.of(context)
                          .pop(const LearningOpenCustomLoopAction()),
                  icon: const Icon(Icons.repeat_rounded, size: 16),
                  label: const Text('Custom Bars'),
                ),
              ],
            ),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final section in activeStage.sections)
                  ChoiceChip(
                    key: ValueKey<String>(
                      'override_section_${section.sectionKey}',
                    ),
                    showCheckmark: false,
                    avatar:
                        snapshot.isSectionMastered(
                          activeStage.variantId,
                          activeStage.stageKey,
                          section.sectionKey,
                        )
                        ? Icon(
                            Icons.check_circle_rounded,
                            size: 16,
                            color: tokens.success,
                          )
                        : null,
                    label: Text(section.label),
                    selected: section.sectionKey == activeSection.sectionKey,
                    onSelected: (_) =>
                        Navigator.of(context)
                            .pop(LearningSelectSectionAction(section)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'STAGE LADDER',
              style: textTheme.labelSmall?.copyWith(
                color: tokens.textMuted,
                letterSpacing: 0.9,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final stage in stages) _buildStageTile(context, stage, tokens),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              key: const ValueKey<String>('learning_override_reset_progress'),
              style: OutlinedButton.styleFrom(
                foregroundColor: tokens.error,
                side: BorderSide(color: tokens.error.withValues(alpha: 0.6)),
              ),
              onPressed: () => _confirmAndPopReset(context),
              icon: const Icon(Icons.restart_alt_rounded, size: 18),
              label: const Text('Reset Progress'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStageTile(
    BuildContext context,
    LearningStage stage,
    AppSemanticColors tokens,
  ) {
    final isSelected = stage.stageKey == activeStage.stageKey;
    final mastered = snapshot.masteredCountForStage(stage);
    final total = stage.sections.length;
    final allDone = total > 0 && mastered >= total;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Material(
        color: isSelected
            ? tokens.accentPrimary.withValues(alpha: 0.14)
            : tokens.elevated,
        borderRadius: BorderRadius.circular(AppRadii.control),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey<String>('override_stage_${stage.orderIndex}'),
          onTap: () =>
              Navigator.of(context).pop(LearningSelectStageAction(stage)),
          child: Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.control),
              border: Border.all(
                color: isSelected
                    ? tokens.accentPrimary
                    : tokens.borderSubtle.withValues(alpha: 0.32),
              ),
            ),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Stage ${stage.orderIndex + 1}: ${stage.title}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        stage.subtitle,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: tokens.textMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                LearnProgressBeads(
                  completedCount: mastered,
                  totalCount: total,
                  isMastered: allDone,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmAndPopReset(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset Piece Progress?'),
        content: const Text(
          'Clear all mastered sections and restart from Stage 1?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey<String>('confirm_reset_progress_button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      Navigator.of(context).pop(const LearningResetProgressAction());
    }
  }
}
