import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/adaptive_coach.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/tempo_ramp_coach.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_progress_beads.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// User selection returned when closing [LearningCoachSheet].
enum LearningCoachActionKind {
  applyPrimary,
  isolateHand,
  fallbackToWaitMode,
  retryCurrent,
}

/// Result payload emitted by [LearningCoachSheet].
final class LearningCoachSheetAction {
  const LearningCoachSheetAction(this.kind, {this.overrideHand});

  final LearningCoachActionKind kind;
  final LearningHandScope? overrideHand;
}

/// Post-run Wait-Mode coaching bottom sheet displaying metrics, weak bars, and next action.
class LearningCoachSheet extends StatelessWidget {
  const LearningCoachSheet({super.key, required this.result});

  final CoachEvaluationResult result;

  /// Presents the coaching summary and resolves to the user's chosen next action.
  static Future<LearningCoachSheetAction?> show(
    BuildContext context, {
    required CoachEvaluationResult result,
  }) {
    return showModalBottomSheet<LearningCoachSheetAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => LearningCoachSheet(result: result),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final summary = result.summary;
    final tempo = result.tempoDetails;
    final accuracyPct = tempo != null
        ? (tempo.summary.timingAccuracy * 100).round()
        : (summary.accuracy * 100).round();
    final isPositive = result.actionKind != CoachActionKind.practiceWeakSection;
    final statusColor =
        (tempo?.tempoMastered ?? false) ||
            result.sectionJustMastered ||
            result.stageCompleted
        ? tokens.success
        : (isPositive ? tokens.accentPrimary : tokens.warning);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: statusColor.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Icon(
                              result.stageCompleted ||
                                      result.sectionJustMastered
                                  ? Icons.check_rounded
                                  : (isPositive
                                        ? Icons.trending_up_rounded
                                        : Icons.loop_rounded),
                              color: statusColor,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  result.headline,
                                  key: const ValueKey<String>(
                                    'coach_sheet_headline',
                                  ),
                                  style: textTheme.titleLarge,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  result.message,
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: tokens.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        decoration: BoxDecoration(
                          color: tokens.elevated,
                          borderRadius: BorderRadius.circular(AppRadii.control),
                          border: Border.all(
                            color: tokens.borderSubtle.withValues(alpha: 0.32),
                          ),
                        ),
                        child: tempo == null
                            ? Wrap(
                                spacing: AppSpacing.lg,
                                runSpacing: AppSpacing.sm,
                                alignment: WrapAlignment.spaceAround,
                                children: <Widget>[
                                  _MetricCell(
                                    label: 'Accuracy',
                                    value: '$accuracyPct%',
                                    color: summary.accuracy >= 0.9
                                        ? tokens.success
                                        : tokens.warning,
                                  ),
                                  _MetricCell(
                                    label: 'Stalls (>1.5s)',
                                    value: '${summary.stallsCount}',
                                    color: summary.stallsCount <= 1
                                        ? tokens.textPrimary
                                        : tokens.warning,
                                  ),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        'Clean Streak',
                                        style: textTheme.labelSmall?.copyWith(
                                          color: tokens.textMuted,
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      LearnProgressBeads(
                                        completedCount: result
                                            .updatedMastery
                                            .cleanPassStreak,
                                        totalCount:
                                            AdaptiveCoach.requiredCleanPasses,
                                        isMastered:
                                            result.updatedMastery.isMastered,
                                        beadSize: 12,
                                        spacing: 8,
                                      ),
                                    ],
                                  ),
                                ],
                              )
                            : _TempoMetricsBlock(
                                tempo: tempo,
                                timingPct: accuracyPct,
                              ),
                      ),
                      if (result.rankedWeaknesses.isNotEmpty) ...<Widget>[
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'TROUBLE SPOTS',
                          style: textTheme.labelSmall?.copyWith(
                            color: tokens.textMuted,
                            letterSpacing: 0.9,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        for (final item in result.rankedWeaknesses.take(3))
                          Padding(
                            padding: const EdgeInsets.only(
                              bottom: AppSpacing.xs,
                            ),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: tokens.warning,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    item.section.barRangeLabel,
                                    style: textTheme.bodyMedium,
                                  ),
                                ),
                                Text(
                                  '${item.wrongCount} err \u00b7 ${item.stallCount} stall',
                                  style: textTheme.labelMedium?.copyWith(
                                    color: tokens.textMuted,
                                    fontFamily: AppFontFamilies.mono,
                                    fontFamilyFallback:
                                        AppFontFamilies.monoFallback,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      if (tempo != null &&
                          tempo.offerWaitModeFallback) ...<Widget>[
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton.icon(
                          key: const ValueKey<String>(
                            'coach_wait_mode_fallback_button',
                          ),
                          onPressed: () => Navigator.of(context).pop(
                            const LearningCoachSheetAction(
                              LearningCoachActionKind.fallbackToWaitMode,
                            ),
                          ),
                          icon: const Icon(Icons.slow_motion_video_rounded),
                          label: const Text('Switch to Wait Mode'),
                        ),
                      ],
                      if (result.suggestedHandScope
                          case final hand?) ...<Widget>[
                        const SizedBox(height: AppSpacing.md),
                        OutlinedButton(
                          key: const ValueKey<String>(
                            'coach_hand_isolation_button',
                          ),
                          onPressed: () => Navigator.of(context).pop(
                            LearningCoachSheetAction(
                              LearningCoachActionKind.isolateHand,
                              overrideHand: hand,
                            ),
                          ),
                          child: Text('Isolate ${hand.label}'),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      TextButton(
                        key: const ValueKey<String>(
                          'coach_retry_section_button',
                        ),
                        onPressed: () => Navigator.of(context).pop(
                          const LearningCoachSheetAction(
                            LearningCoachActionKind.retryCurrent,
                          ),
                        ),
                        child: const Text('Repeat Current Section'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              FilledButton(
                key: const ValueKey<String>('coach_primary_action_button'),
                onPressed: () => Navigator.of(context).pop(
                  const LearningCoachSheetAction(
                    LearningCoachActionKind.applyPrimary,
                  ),
                ),
                child: Text(result.primaryActionLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TempoMetricsBlock extends StatelessWidget {
  const _TempoMetricsBlock({required this.tempo, required this.timingPct});

  final TempoCoachDetails tempo;
  final int timingPct;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final sum = tempo.summary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Wrap(
          spacing: AppSpacing.lg,
          runSpacing: AppSpacing.sm,
          alignment: WrapAlignment.spaceAround,
          children: <Widget>[
            _MetricCell(
              label: 'Timing (${sum.speedPercent}%)',
              value: '$timingPct%',
              color: sum.isCleanTempoPass ? tokens.success : tokens.warning,
            ),
            _MetricCell(
              label: 'On Time',
              value: '${sum.onTimeCount}',
              color: tokens.success,
            ),
            _MetricCell(
              label: 'Off Beat',
              value: '${sum.offBeatCount}',
              color: sum.offBeatCount == 0
                  ? tokens.textPrimary
                  : tokens.warning,
            ),
            _MetricCell(
              label: 'Missed',
              value: '${sum.missedCount}',
              color: sum.missedCount == 0 ? tokens.textPrimary : tokens.error,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          key: const ValueKey<String>('coach_tempo_ramp_progress'),
          spacing: AppSpacing.xs + 2,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            Text(
              'Speed Ramp:',
              style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
            ),
            for (final step in tempo.rampSteps)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: step == tempo.nextSpeedPercent
                      ? tokens.accentPrimary.withValues(alpha: 0.18)
                      : tokens.surface,
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                  border: Border.all(
                    color: step == tempo.nextSpeedPercent
                        ? tokens.accentPrimary
                        : tokens.borderSubtle.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  '$step%',
                  style: textTheme.labelSmall?.copyWith(
                    color: step == tempo.nextSpeedPercent
                        ? tokens.accentPrimary
                        : tokens.textMuted,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ),
            if (tempo.tempoMastered)
              Icon(Icons.verified_rounded, size: 16, color: tokens.success),
          ],
        ),
      ],
    );
  }
}

class _MetricCell extends StatelessWidget {
  const _MetricCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final tokens = context.semanticColors;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          label,
          style: textTheme.labelSmall?.copyWith(color: tokens.textMuted),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: textTheme.titleLarge?.copyWith(
            color: color,
            fontFamily: AppFontFamilies.mono,
            fontFamilyFallback: AppFontFamilies.monoFallback,
          ),
        ),
      ],
    );
  }
}
