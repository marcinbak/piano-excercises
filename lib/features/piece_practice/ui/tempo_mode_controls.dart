import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact Tempo-Mode controls: Wait/Tempo toggle, timing tolerance, speed presets, and count-in badge.
class TempoModeControls extends StatelessWidget {
  const TempoModeControls({
    super.key,
    required this.isTempoMode,
    required this.tolerance,
    required this.speedPercent,
    required this.onModeChanged,
    required this.onToleranceChanged,
    required this.onSpeedPercentChanged,
    this.countInBeatLabel,
    this.effectiveBpm,
    this.isPaused = false,
    this.isDisabled = false,
    this.isCompact = false,
    this.onRestartTempo,
  });

  static const List<int> speedPresets = <int>[70, 85, 100];

  final bool isTempoMode;
  final TimingTolerance tolerance;
  final int speedPercent;
  final ValueChanged<bool> onModeChanged;
  final ValueChanged<TimingTolerance> onToleranceChanged;
  final ValueChanged<int> onSpeedPercentChanged;
  final String? countInBeatLabel;
  final int? effectiveBpm;
  final bool isPaused;
  final bool isDisabled;
  final bool isCompact;
  final VoidCallback? onRestartTempo;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;

    return Wrap(
      key: const ValueKey<String>('tempo_mode_controls'),
      spacing: AppSpacing.xs + 2,
      runSpacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        _ModeToggleGroup(
          isTempoMode: isTempoMode,
          isDisabled: isDisabled,
          tokens: tokens,
          onModeChanged: onModeChanged,
        ),
        if (isTempoMode) ...<Widget>[
          for (final item in TimingTolerance.values)
            ChoiceChip(
              key: ValueKey<String>('tempo_tolerance_${item.name}'),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(item.label),
              selected: tolerance == item,
              onSelected: isDisabled ? null : (_) => onToleranceChanged(item),
            ),
          for (final pct in speedPresets)
            ChoiceChip(
              key: ValueKey<String>('tempo_speed_$pct'),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(
                '$pct%',
                style: textTheme.labelMedium?.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              selected: speedPercent == pct,
              onSelected: isDisabled ? null : (_) => onSpeedPercentChanged(pct),
            ),
          if (onRestartTempo != null)
            ActionChip(
              key: const ValueKey<String>('tempo_restart_button'),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: Icon(
                Icons.replay_rounded,
                size: 15,
                color: tokens.textPrimary,
              ),
              label: Text(
                effectiveBpm != null ? '$effectiveBpm BPM' : 'Restart',
                style: textTheme.labelMedium?.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              tooltip: 'Restart Tempo-Mode count-in',
              onPressed: isDisabled ? null : onRestartTempo,
            ),
          if (countInBeatLabel != null)
            _CountInIndicatorBadge(
              label: countInBeatLabel!,
              tokens: tokens,
              disableAnimations: disableAnimations,
            )
          else if (isPaused)
            Container(
              key: const ValueKey<String>('tempo_paused_indicator'),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: tokens.warning.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(AppRadii.pill),
                border: Border.all(
                  color: tokens.warning.withValues(alpha: 0.45),
                ),
              ),
              child: Text(
                'Paused',
                style: textTheme.labelSmall?.copyWith(color: tokens.warning),
              ),
            ),
        ],
      ],
    );
  }
}

class _ModeToggleGroup extends StatelessWidget {
  const _ModeToggleGroup({
    required this.isTempoMode,
    required this.isDisabled,
    required this.tokens,
    required this.onModeChanged,
  });

  final bool isTempoMode;
  final bool isDisabled;
  final AppSemanticColors tokens;
  final ValueChanged<bool> onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ChoiceChip(
            key: const ValueKey<String>('tempo_mode_wait_chip'),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: Colors.transparent,
            selectedColor: tokens.accentPrimary.withValues(alpha: 0.18),
            side: BorderSide.none,
            label: const Text('Wait'),
            selected: !isTempoMode,
            onSelected: isDisabled ? null : (_) => onModeChanged(false),
          ),
          ChoiceChip(
            key: const ValueKey<String>('tempo_mode_tempo_chip'),
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: Colors.transparent,
            selectedColor: tokens.accentPrimary.withValues(alpha: 0.18),
            side: BorderSide.none,
            label: const Text('Tempo'),
            selected: isTempoMode,
            onSelected: isDisabled ? null : (_) => onModeChanged(true),
          ),
        ],
      ),
    );
  }
}

class _CountInIndicatorBadge extends StatelessWidget {
  const _CountInIndicatorBadge({
    required this.label,
    required this.tokens,
    required this.disableAnimations,
  });

  final String label;
  final AppSemanticColors tokens;
  final bool disableAnimations;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: tokens.accentPrimary,
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    return Container(
      key: const ValueKey<String>('tempo_count_in_indicator'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: tokens.accentPrimary.withValues(
          alpha: disableAnimations ? 0.14 : 0.20,
        ),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: tokens.accentPrimary.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.timer_outlined, size: 14, color: tokens.accentPrimary),
          const SizedBox(width: AppSpacing.xs),
          Flexible(child: Text(label, style: style)),
        ],
      ),
    );
  }
}
