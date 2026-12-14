import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_coach.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_session_state.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact guided header showing stage pill, Tempo/Wait controls, section chips, and live metrics.
class GuidedPracticeHeader extends StatelessWidget {
  const GuidedPracticeHeader({
    super.key,
    required this.sessionState,
    required this.currentMeasureNumber,
    required this.isCompact,
    required this.onSelectSection,
    required this.onSelectHand,
    required this.onToggleWhiteKeys,
    this.tempoState,
    this.onSelectMode,
    this.onSelectTolerance,
    this.onSelectTempoSpeed,
    this.onRestartTempo,
  });

  final LearningSessionState sessionState;
  final int currentMeasureNumber;
  final bool isCompact;
  final ValueChanged<LearningSection> onSelectSection;
  final ValueChanged<LearningHandScope> onSelectHand;
  final ValueChanged<bool> onToggleWhiteKeys;
  final TempoPracticeState? tempoState;
  final ValueChanged<LearningMode>? onSelectMode;
  final ValueChanged<TimingTolerancePreset>? onSelectTolerance;
  final ValueChanged<int>? onSelectTempoSpeed;
  final VoidCallback? onRestartTempo;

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
    final isTempo = sessionState.activeMode == LearningMode.tempo;
    final displayMeasure = isTempo && (tempoState?.activeMeasureNumber ?? 0) > 0
        ? tempoState!.activeMeasureNumber
        : currentMeasureNumber;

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
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: isCompact ? 96 : 200),
        child: SingleChildScrollView(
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
                      sessionState.activeMode.label,
                      style: textTheme.labelSmall?.copyWith(
                        color: isTempo
                            ? tokens.accentPrimary
                            : tokens.textMuted,
                      ),
                    ),
                  ),
                  Text(
                    isTempo
                        ? 'M.$displayMeasure/$measureCount \u00b7 ${sessionState.tempoSpeedPercent}% \u00b7 ${tempoState?.onTimeCount ?? 0}g/${tempoState?.offBeatCount ?? 0}a/${tempoState?.missedCount ?? 0}m'
                        : 'M.$displayMeasure/$measureCount \u00b7 Streak $streak/${AdaptiveCoach.requiredCleanPasses}',
                    key: const ValueKey<String>('learning_live_metrics'),
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.textPrimary,
                      fontFamily: AppFontFamilies.mono,
                      fontFamilyFallback: AppFontFamilies.monoFallback,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  if (isTempo) _TempoRampStrip(sessionState: sessionState),
                  if (!isTempo &&
                      (sessionState.wrongNotesCount > 0 ||
                          sessionState.stallsCount > 0))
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
              if (onSelectMode != null &&
                  onSelectTolerance != null &&
                  onSelectTempoSpeed != null) ...<Widget>[
                SizedBox(height: isCompact ? AppSpacing.xs : AppSpacing.xs + 2),
                TempoModeControls(
                  isTempoMode: isTempo,
                  tolerance: LearningStageMapper.toTimingTolerance(
                    sessionState.tempoTolerance,
                  ),
                  speedPercent: sessionState.tempoSpeedPercent,
                  countInBeatLabel: tempoState?.countInBeatLabel,
                  effectiveBpm: tempoState?.effectiveBpm,
                  isPaused: tempoState?.isPaused ?? false,
                  isDisabled: sessionState.isTransitioning,
                  isCompact: isCompact,
                  onModeChanged: (enabled) => onSelectMode!(
                    enabled ? LearningMode.tempo : LearningMode.wait,
                  ),
                  onToleranceChanged: (tol) => onSelectTolerance!(
                    LearningStageMapper.fromTimingTolerance(tol),
                  ),
                  onSpeedPercentChanged: onSelectTempoSpeed!,
                  onRestartTempo: onRestartTempo,
                ),
              ],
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
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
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
        ),
      ),
    );
  }
}

class _TempoRampStrip extends StatelessWidget {
  const _TempoRampStrip({required this.sessionState});

  final LearningSessionState sessionState;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final mastered = sessionState.tempoMastered;
    final currentPct = sessionState.tempoSpeedPercent;

    return Container(
      key: const ValueKey<String>('learning_tempo_ramp_strip'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: mastered
            ? tokens.success.withValues(alpha: 0.14)
            : tokens.elevated,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(
          color: mastered
              ? tokens.success.withValues(alpha: 0.45)
              : tokens.borderSubtle.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (mastered) ...<Widget>[
            Icon(
              Icons.verified_rounded,
              key: const ValueKey<String>('learning_tempo_mastered_badge'),
              size: 14,
              color: tokens.success,
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                'Tempo Mastered',
                style: textTheme.labelSmall?.copyWith(color: tokens.success),
              ),
            ),
          ] else
            Flexible(
              child: Text(
                'Ramp ${TempoRampCoach.speedRampPercents.map((p) => p == currentPct ? '[$p%]' : '$p%').join(' \u2192 ')}',
                style: textTheme.labelSmall?.copyWith(
                  color: tokens.textMuted,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
