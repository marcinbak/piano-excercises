import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Variant selection binding for [PieceScoreHeaderBar].
final class PieceScoreVariantControl {
  const PieceScoreVariantControl({
    required this.selectedVariant,
    required this.onSelectVariant,
  });

  final ScoreVariant selectedVariant;
  final ValueChanged<ScoreVariant> onSelectVariant;
}

/// Hand-mode selection binding for [PieceScoreHeaderBar].
final class PieceScoreHandControl {
  const PieceScoreHandControl({
    required this.handMode,
    required this.onSelectHandMode,
  });

  final HandMode handMode;
  final ValueChanged<HandMode> onSelectHandMode;
}

/// Cursor stepping callbacks (`null` disables the corresponding button).
final class PieceScoreStepControls {
  const PieceScoreStepControls({
    this.onPrevSlice,
    this.onNextSlice,
    this.onResetSlice,
  });

  final VoidCallback? onPrevSlice;
  final VoidCallback? onNextSlice;
  final VoidCallback? onResetSlice;
}

/// Measure-loop status and modal triggers displayed in [PieceScoreHeaderBar].
final class PieceScoreLoopControls {
  const PieceScoreLoopControls({
    this.loopLabel,
    this.onOpenLoopSheet,
    this.onClearLoop,
  });

  final String? loopLabel;
  final VoidCallback? onOpenLoopSheet;
  final VoidCallback? onClearLoop;
}

/// Cursor indicator and navigation bindings displayed in [PieceScoreHeaderBar].
final class PieceScoreCursorBarData {
  const PieceScoreCursorBarData({
    required this.measureNumber,
    required this.measureCount,
    this.stepControls = const PieceScoreStepControls(),
    this.loopControls = const PieceScoreLoopControls(),
  });

  final int measureNumber;
  final int measureCount;
  final PieceScoreStepControls stepControls;
  final PieceScoreLoopControls loopControls;

  bool get canStepPrev => stepControls.onPrevSlice != null;
  bool get canStepNext => stepControls.onNextSlice != null;
  bool get canReset => stepControls.onResetSlice != null;
  VoidCallback? get onPrevSlice => stepControls.onPrevSlice;
  VoidCallback? get onNextSlice => stepControls.onNextSlice;
  VoidCallback? get onResetSlice => stepControls.onResetSlice;
  String? get loopLabel => loopControls.loopLabel;
  VoidCallback? get onOpenLoopSheet => loopControls.onOpenLoopSheet;
  VoidCallback? get onClearLoop => loopControls.onClearLoop;
}

/// Slim top practice bar for artist metadata, variants, hand mode, loop, and measure badge.
class PieceScoreHeaderBar extends StatelessWidget {
  const PieceScoreHeaderBar({
    super.key,
    required this.piece,
    required this.variantControl,
    required this.handControl,
    this.cursor,
    this.playbackControls,
    this.tempoControls,
  });

  final Piece piece;
  final PieceScoreVariantControl variantControl;
  final PieceScoreHandControl handControl;
  final PieceScoreCursorBarData? cursor;
  final Widget? playbackControls;
  final Widget? tempoControls;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;
    final showVariants = piece.variants.length > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (piece.artist.isNotEmpty) ...<Widget>[
          Text(
            piece.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: tokens.textMuted),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
        ],
        if (showVariants) ...<Widget>[
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs + 2,
            children: <Widget>[
              for (final variant in piece.variants)
                ChoiceChip(
                  key: ValueKey<String>('variant_chip_${variant.id}'),
                  showCheckmark: false,
                  label: Text(
                    'Tier ${variant.difficultyTier.tier}: ${variant.label}',
                    overflow: TextOverflow.ellipsis,
                  ),
                  selected: variant.id == variantControl.selectedVariant.id,
                  onSelected: (_) => variantControl.onSelectVariant(variant),
                ),
            ],
          ),
          if (cursor != null) const SizedBox(height: AppSpacing.xs + 2),
        ],
        if (tempoControls != null) ...<Widget>[
          tempoControls!,
          if (cursor != null) const SizedBox(height: AppSpacing.xs + 2),
        ],
        if (cursor != null) _buildPracticeControls(tokens, cursor!),
      ],
    );
  }

  Widget _buildPracticeControls(
    AppSemanticColors tokens,
    PieceScoreCursorBarData activeCursor,
  ) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs + 2,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        ?playbackControls,
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: tokens.borderSubtle.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              for (final mode in HandMode.values)
                _HandModeChip(
                  mode: mode,
                  selected: handControl.handMode == mode,
                  onSelect: () => handControl.onSelectHandMode(mode),
                ),
            ],
          ),
        ),
        if (activeCursor.onOpenLoopSheet != null)
          _LoopChipRow(cursor: activeCursor, tokens: tokens),
        _MeasureBadge(
          measureNumber: activeCursor.measureNumber,
          measureCount: activeCursor.measureCount,
        ),
      ],
    );
  }
}

/// Docked Midnight Conservatory bottom transport bar for cursor stepping and playback.
class PieceScoreTransportDock extends StatelessWidget {
  const PieceScoreTransportDock({
    super.key,
    this.cursor,
    this.playbackControls,
    this.isCompact = false,
  });

  final PieceScoreCursorBarData? cursor;
  final Widget? playbackControls;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    if (cursor == null && playbackControls == null) {
      return const SizedBox.shrink();
    }
    final tokens = context.semanticColors;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        isCompact ? AppSpacing.xs : AppSpacing.sm,
        AppSpacing.md,
        isCompact ? AppSpacing.xs : AppSpacing.sm + 2,
      ),
      child: Center(
        child: Container(
          key: const ValueKey<String>('piece_score_transport_dock'),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.xs + 2,
          ),
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(AppRadii.pill),
            border: Border.all(
              color: tokens.borderSubtle.withValues(alpha: 0.38),
            ),
          ),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (cursor != null) _CursorStepRow(cursor: cursor!),
              ?playbackControls,
            ],
          ),
        ),
      ),
    );
  }
}

class _HandModeChip extends StatelessWidget {
  const _HandModeChip({
    required this.mode,
    required this.selected,
    required this.onSelect,
  });

  final HandMode mode;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final icon = _buildIcon(selected ? tokens.accentPrimary : tokens.textMuted);
    return ChoiceChip(
      key: ValueKey<String>('hand_mode_${mode.name}'),
      tooltip: mode.label,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      backgroundColor: Colors.transparent,
      selectedColor: tokens.accentPrimary.withValues(alpha: 0.18),
      side: BorderSide.none,
      avatar: selected ? icon : null,
      label: selected
          ? Text(
              mode.shortLabel,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: tokens.accentPrimary),
            )
          : icon,
      labelPadding: EdgeInsets.symmetric(horizontal: selected ? 4 : 0),
      padding: EdgeInsets.symmetric(horizontal: selected ? 8 : 6, vertical: 4),
      selected: selected,
      onSelected: (_) => onSelect(),
    );
  }

  Widget _buildIcon(Color color) => switch (mode) {
    HandMode.both => Icon(Icons.piano_rounded, size: 15, color: color),
    HandMode.right => Icon(Icons.back_hand_outlined, size: 15, color: color),
    HandMode.left => Transform.flip(
      flipX: true,
      child: Icon(Icons.back_hand_outlined, size: 15, color: color),
    ),
  };
}

class _LoopChipRow extends StatelessWidget {
  const _LoopChipRow({required this.cursor, required this.tokens});

  final PieceScoreCursorBarData cursor;
  final AppSemanticColors tokens;

  @override
  Widget build(BuildContext context) {
    final isLoopActive = cursor.loopLabel != null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ActionChip(
          key: const ValueKey<String>('score_loop_button'),
          visualDensity: VisualDensity.compact,
          avatar: Icon(
            Icons.repeat_rounded,
            size: 16,
            color: isLoopActive ? tokens.accentPrimary : tokens.textMuted,
          ),
          label: Text(
            cursor.loopLabel ?? 'Loop',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: isLoopActive ? tokens.accentPrimary : tokens.textPrimary,
            ),
          ),
          backgroundColor: isLoopActive
              ? tokens.accentPrimary.withValues(alpha: 0.16)
              : tokens.surface,
          side: BorderSide(
            color: isLoopActive
                ? tokens.accentPrimary.withValues(alpha: 0.5)
                : tokens.borderSubtle.withValues(alpha: 0.35),
          ),
          onPressed: cursor.onOpenLoopSheet,
        ),
        if (isLoopActive && cursor.onClearLoop != null)
          IconButton(
            key: const ValueKey<String>('score_clear_loop_button'),
            tooltip: 'Clear loop',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 18, color: tokens.textMuted),
            onPressed: cursor.onClearLoop,
          ),
      ],
    );
  }
}

class _MeasureBadge extends StatelessWidget {
  const _MeasureBadge({
    required this.measureNumber,
    required this.measureCount,
  });

  final int measureNumber;
  final int measureCount;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Container(
      key: const ValueKey<String>('score_measure_indicator'),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs + 2,
      ),
      decoration: BoxDecoration(
        color: tokens.elevated,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.3)),
      ),
      child: Text(
        'Measure $measureNumber / $measureCount',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: tokens.textPrimary,
          fontFamily: AppFontFamilies.mono,
          fontFamilyFallback: AppFontFamilies.monoFallback,
        ),
      ),
    );
  }
}

class _CursorStepRow extends StatelessWidget {
  const _CursorStepRow({required this.cursor});

  final PieceScoreCursorBarData cursor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton(
          key: const ValueKey<String>('score_reset_slice'),
          tooltip: 'Restart',
          visualDensity: VisualDensity.compact,
          color: tokens.textPrimary,
          icon: const Icon(Icons.first_page_rounded),
          onPressed: cursor.canReset ? cursor.onResetSlice : null,
        ),
        IconButton(
          key: const ValueKey<String>('score_prev_slice'),
          tooltip: 'Previous beat',
          visualDensity: VisualDensity.compact,
          color: tokens.textPrimary,
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: cursor.canStepPrev ? cursor.onPrevSlice : null,
        ),
        IconButton(
          key: const ValueKey<String>('score_next_slice'),
          tooltip: 'Next beat',
          visualDensity: VisualDensity.compact,
          color: tokens.textPrimary,
          icon: const Icon(Icons.chevron_right_rounded),
          onPressed: cursor.canStepNext ? cursor.onNextSlice : null,
        ),
      ],
    );
  }
}
