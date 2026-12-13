import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/score_editor/domain/score_draft_mutations.dart';
import 'package:piano_exercises/features/score_editor/state/score_editor_controller.dart';
import 'package:piano_exercises/features/score_editor/state/score_editor_state.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact Midnight Conservatory strip displaying playback, history, setup, and bar controls.
class ScoreEditorHeaderStrip extends StatelessWidget {
  const ScoreEditorHeaderStrip({
    super.key,
    required this.state,
    required this.controller,
    required this.onOpenSetup,
    required this.onResetScore,
    required this.isPlaying,
    required this.onPlay,
    required this.onStop,
    required this.isCompact,
  });

  final ScoreEditorState state;
  final ScoreEditorController controller;
  final VoidCallback onOpenSetup;
  final VoidCallback onResetScore;
  final bool isPlaying;
  final VoidCallback onPlay;
  final VoidCallback onStop;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;
    final draft = state.draft;
    final notes = draft.notesAtCursor;
    final selectedIdx = state.selectedNoteIndex;
    final activeNote =
        (notes.isNotEmpty &&
            selectedIdx != null &&
            selectedIdx >= 0 &&
            selectedIdx < notes.length)
        ? notes[selectedIdx]
        : (notes.isNotEmpty ? notes.first : null);
    final noteSummary = activeNote == null
        ? 'Rest'
        : '${activeNote.staffNote.pitchName} '
              '(${activeNote.staffNote.clef == Clef.treble ? 'RH' : 'LH'})';

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: isCompact ? AppSpacing.xs : AppSpacing.sm,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ScorePlaybackControls(
            keyPrefix: 'editor',
            isPlaying: isPlaying,
            hasPlayableNotes: draft.hasAnyNotes,
            onPlay: onPlay,
            onStop: onStop,
            showSpeedChip: false,
          ),
          _StripDivider(tokens: tokens),
          IconButton(
            key: const ValueKey<String>('editor-undo-button'),
            tooltip: 'Undo',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.undo_rounded, size: 20),
            onPressed: state.canUndo ? controller.undo : null,
          ),
          IconButton(
            key: const ValueKey<String>('editor-redo-button'),
            tooltip: 'Redo',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.redo_rounded, size: 20),
            onPressed: state.canRedo ? controller.redo : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          ActionChip(
            key: const ValueKey<String>('editor-reset-button'),
            tooltip: 'Clear all notes',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            avatar: const Icon(Icons.restart_alt_rounded, size: 16),
            label: const Text('Reset'),
            onPressed: draft.canClearScore ? onResetScore : null,
          ),
          _StripDivider(tokens: tokens),
          ActionChip(
            key: const ValueKey<String>('editor-open-setup-button'),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            avatar: Icon(
              Icons.tune_rounded,
              size: 16,
              color: tokens.accentPrimary,
            ),
            label: Text('${draft.scale.label} · ${draft.timeSignature.label}'),
            onPressed: onOpenSetup,
          ),
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            key: const ValueKey<String>('editor-add-measure-button'),
            tooltip: 'Add measure',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.playlist_add_rounded, size: 20),
            onPressed: controller.addMeasure,
          ),
          IconButton(
            key: const ValueKey<String>('editor-delete-measure-button'),
            tooltip: 'Delete measure',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.delete_sweep_outlined, size: 20),
            onPressed: controller.deleteCurrentMeasure,
          ),
          _StripDivider(tokens: tokens),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 2,
              vertical: AppSpacing.xs + 1,
            ),
            decoration: BoxDecoration(
              color: tokens.elevated,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(
                color: tokens.borderSubtle.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              'Bar ${draft.cursor.measureIndex + 1}/${draft.measures.length} • '
              'Beat ${draft.cursor.beatOffset}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: tokens.textPrimary,
                fontFamily: AppFontFamilies.mono,
                fontFamilyFallback: AppFontFamilies.monoFallback,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.sm + 2,
              vertical: AppSpacing.xs + 1,
            ),
            decoration: BoxDecoration(
              color: activeNote != null
                  ? tokens.accentPrimary.withValues(alpha: 0.14)
                  : tokens.surface,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(
                color: activeNote != null
                    ? tokens.accentPrimary.withValues(alpha: 0.45)
                    : tokens.borderSubtle.withValues(alpha: 0.3),
              ),
            ),
            child: Text(
              noteSummary,
              style: theme.textTheme.labelMedium?.copyWith(
                color: activeNote != null
                    ? tokens.accentPrimary
                    : tokens.textMuted,
                fontFamily: AppFontFamilies.mono,
                fontFamilyFallback: AppFontFamilies.monoFallback,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StripDivider extends StatelessWidget {
  const _StripDivider({required this.tokens});

  final AppSemanticColors tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      color: tokens.borderSubtle.withValues(alpha: 0.3),
    );
  }
}
