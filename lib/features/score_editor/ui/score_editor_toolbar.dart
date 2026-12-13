import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/score_editor/domain/score_draft_models.dart';
import 'package:piano_exercises/features/score_editor/state/score_editor_controller.dart';
import 'package:piano_exercises/features/score_editor/state/score_editor_state.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact Midnight Conservatory two-row step-time rhythm and touch pitch toolbar.
class ScoreEditorToolbar extends StatelessWidget {
  const ScoreEditorToolbar({
    super.key,
    required this.state,
    required this.controller,
    required this.isCompact,
  });

  final ScoreEditorState state;
  final ScoreEditorController controller;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final verticalPad = isCompact ? 2.0 : 5.0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tokens.surface,
        border: Border(
          top: BorderSide(color: tokens.borderSubtle.withValues(alpha: 0.35)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: verticalPad,
            ),
            child: _RhythmToolbarRow(state: state, controller: controller),
          ),
          const Divider(height: 1),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.sm,
              vertical: verticalPad,
            ),
            child: _PitchToolbarRow(state: state, controller: controller),
          ),
        ],
      ),
    );
  }
}

class _RhythmToolbarRow extends StatelessWidget {
  const _RhythmToolbarRow({required this.state, required this.controller});

  static const List<(NoteBaseDuration, String)> _durations =
      <(NoteBaseDuration, String)>[
        (NoteBaseDuration.whole, '1'),
        (NoteBaseDuration.half, '1/2'),
        (NoteBaseDuration.quarter, '1/4'),
        (NoteBaseDuration.eighth, '1/8'),
        (NoteBaseDuration.sixteenth, '1/16'),
      ];

  final ScoreEditorState state;
  final ScoreEditorController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final selectedDur = state.draft.selectedDuration;
    final hasNotes = state.notesAtCursor.isNotEmpty;
    final isTied = state.notesAtCursor.any(
      (n) => n.tie == TieType.start || n.tie == TieType.continueTie,
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          IconButton(
            key: const ValueKey<String>('editor-prev-slice'),
            tooltip: 'Previous beat',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_left_rounded),
            onPressed: controller.moveCursorPrev,
          ),
          IconButton(
            key: const ValueKey<String>('editor-next-slice'),
            tooltip: 'Next beat',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chevron_right_rounded),
            onPressed: controller.moveCursorNext,
          ),
          for (final (base, label) in _durations) ...<Widget>[
            const SizedBox(width: AppSpacing.xs),
            _EditorChoiceChip(
              key: ValueKey<String>('editor-duration-${base.name}'),
              label: label,
              mono: true,
              selected: selectedDur.base == base,
              onSelected: (_) => controller.setBaseDuration(base),
            ),
          ],
          const SizedBox(width: AppSpacing.xs),
          _EditorChoiceChip(
            key: const ValueKey<String>('editor-dot-toggle'),
            label: '.',
            mono: true,
            selected: selectedDur.dots > 0,
            onSelected: (_) => controller.toggleDot(),
          ),
          const SizedBox(width: AppSpacing.xs + 2),
          ActionChip(
            key: const ValueKey<String>('editor-insert-rest'),
            visualDensity: VisualDensity.compact,
            backgroundColor: tokens.elevated,
            side: BorderSide(color: tokens.borderSubtle.withValues(alpha: 0.3)),
            label: const Text('Rest'),
            onPressed: controller.insertRest,
          ),
          const SizedBox(width: AppSpacing.xs),
          _EditorChoiceChip(
            key: const ValueKey<String>('editor-tie-toggle'),
            label: 'Tie',
            selected: isTied,
            onSelected: hasNotes ? (_) => controller.toggleTieAtCursor() : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          IconButton(
            key: const ValueKey<String>('editor-insert-slice'),
            tooltip: 'Insert gap',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_box_outlined, size: 20),
            onPressed: controller.insertEmptySlice,
          ),
          IconButton(
            key: const ValueKey<String>('editor-delete-slice'),
            tooltip: 'Delete at cursor',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.backspace_outlined, size: 20),
            onPressed: hasNotes ? controller.deleteAtCursor : null,
          ),
        ],
      ),
    );
  }
}

class _PitchToolbarRow extends StatelessWidget {
  const _PitchToolbarRow({required this.state, required this.controller});

  final ScoreEditorState state;
  final ScoreEditorController controller;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final notes = state.notesAtCursor;
    final hasNotes = notes.isNotEmpty;
    final idx = hasNotes
        ? (state.selectedNoteIndex ?? 0).clamp(0, notes.length - 1)
        : null;
    final DraftNoteEvent? selectedNote = idx == null ? null : notes[idx];
    final cycleLabel = selectedNote == null
        ? 'Note'
        : '${idx! + 1}/${notes.length} ${selectedNote.staffNote.pitchName}';

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: <Widget>[
          ActionChip(
            key: const ValueKey<String>('editor-cycle-note'),
            visualDensity: VisualDensity.compact,
            backgroundColor: tokens.elevated,
            side: BorderSide(color: tokens.borderSubtle.withValues(alpha: 0.3)),
            label: Text(cycleLabel),
            onPressed: hasNotes ? controller.cycleSelectedNote : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          ActionChip(
            key: const ValueKey<String>('editor-add-note'),
            visualDensity: VisualDensity.compact,
            backgroundColor: tokens.accentPrimary.withValues(alpha: 0.16),
            side: BorderSide(
              color: tokens.accentPrimary.withValues(alpha: 0.45),
            ),
            avatar: Icon(
              Icons.add_rounded,
              size: 16,
              color: tokens.accentPrimary,
            ),
            label: Text(
              'Note',
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: tokens.accentPrimary),
            ),
            onPressed: controller.addTouchNote,
          ),
          IconButton(
            key: const ValueKey<String>('editor-pitch-down'),
            tooltip: 'Step pitch down',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_downward_rounded, size: 20),
            onPressed: hasNotes
                ? () => controller.stepSelectedNotePitch(-1)
                : null,
          ),
          IconButton(
            key: const ValueKey<String>('editor-pitch-up'),
            tooltip: 'Step pitch up',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.arrow_upward_rounded, size: 20),
            onPressed: hasNotes
                ? () => controller.stepSelectedNotePitch(1)
                : null,
          ),
          _EditorChoiceChip(
            key: const ValueKey<String>('editor-accidental-flat'),
            label: '♭',
            selected: selectedNote?.explicitAccidental == Accidental.flat,
            onSelected: hasNotes
                ? (_) => controller.setSelectedNoteAccidental(Accidental.flat)
                : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          _EditorChoiceChip(
            key: const ValueKey<String>('editor-accidental-natural'),
            label: '♮',
            selected: selectedNote?.explicitAccidental == Accidental.natural,
            onSelected: hasNotes
                ? (_) =>
                      controller.setSelectedNoteAccidental(Accidental.natural)
                : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          _EditorChoiceChip(
            key: const ValueKey<String>('editor-accidental-sharp'),
            label: '♯',
            selected: selectedNote?.explicitAccidental == Accidental.sharp,
            onSelected: hasNotes
                ? (_) => controller.setSelectedNoteAccidental(Accidental.sharp)
                : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          _EditorChoiceChip(
            key: const ValueKey<String>('editor-accidental-key'),
            label: 'Key',
            selected: hasNotes && selectedNote?.explicitAccidental == null,
            onSelected: hasNotes
                ? (_) => controller.setSelectedNoteAccidental(null)
                : null,
          ),
          const SizedBox(width: AppSpacing.xs),
          ActionChip(
            key: const ValueKey<String>('editor-flip-clef'),
            visualDensity: VisualDensity.compact,
            backgroundColor: tokens.elevated,
            side: BorderSide(color: tokens.borderSubtle.withValues(alpha: 0.3)),
            label: Text(
              selectedNote == null
                  ? 'Clef'
                  : (selectedNote.staffNote.clef == Clef.treble
                        ? 'To Bass'
                        : 'To Treble'),
            ),
            onPressed: hasNotes ? controller.flipSelectedNoteClef : null,
          ),
        ],
      ),
    );
  }
}

class _EditorChoiceChip extends StatelessWidget {
  const _EditorChoiceChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.mono = false,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final isDisabled = onSelected == null;
    final labelColor = isDisabled
        ? tokens.textPrimary.withValues(alpha: 0.38)
        : (selected ? tokens.accentPrimary : tokens.textPrimary);
    return ChoiceChip(
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      backgroundColor: tokens.elevated,
      selectedColor: tokens.accentPrimary.withValues(alpha: 0.18),
      side: BorderSide(
        color: isDisabled
            ? tokens.borderSubtle.withValues(alpha: 0.18)
            : (selected
                  ? tokens.accentPrimary.withValues(alpha: 0.6)
                  : tokens.borderSubtle.withValues(alpha: 0.3)),
      ),
      label: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: labelColor,
          fontFamily: mono ? AppFontFamilies.mono : null,
          fontFamilyFallback: mono ? AppFontFamilies.monoFallback : null,
        ),
      ),
      selected: selected,
      onSelected: onSelected,
    );
  }
}
