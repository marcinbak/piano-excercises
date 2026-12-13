import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/midi/domain/midi_note_event.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Live MIDI monitor card displaying the most recent note event and velocity meter.
class MidiInputCheckCard extends StatelessWidget {
  const MidiInputCheckCard({
    super.key,
    required this.latestEvent,
    required this.onClear,
  });

  final MidiNoteEvent? latestEvent;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;
    final event = latestEvent;

    return Container(
      key: const ValueKey<String>('midi-input-check-card'),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text('Input Check', style: theme.textTheme.titleMedium),
              ),
              TextButton.icon(
                onPressed: event == null ? null : onClear,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Clear'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (event == null)
            Text(
              'Play any key on your connected piano to verify input.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tokens.textMuted,
              ),
            )
          else ...<Widget>[
            Wrap(
              spacing: AppSpacing.sm + 2,
              runSpacing: AppSpacing.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  event.noteName,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFamily: AppFontFamilies.mono,
                    fontFamilyFallback: AppFontFamilies.monoFallback,
                    fontWeight: FontWeight.w700,
                    color: tokens.accentPrimary,
                  ),
                ),
                _StatusBadge(isNoteOn: event.isNoteOn),
                Text(
                  'Ch ${event.channel + 1}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
                Text(
                  'Vel ${event.velocity}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tokens.textMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm + 2),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadii.pill),
              child: LinearProgressIndicator(
                value: (event.velocity / 127).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: tokens.elevated,
                valueColor: AlwaysStoppedAnimation<Color>(
                  event.isNoteOn ? tokens.accentPrimary : tokens.textMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.isNoteOn});

  final bool isNoteOn;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final bg = isNoteOn
        ? tokens.success.withValues(alpha: 0.14)
        : tokens.elevated;
    final border = isNoteOn
        ? tokens.success.withValues(alpha: 0.45)
        : tokens.borderSubtle.withValues(alpha: 0.3);
    final fg = isNoteOn ? tokens.success : tokens.textMuted;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: border),
      ),
      child: Text(
        isNoteOn ? 'Note On' : 'Note Off',
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: fg, fontWeight: FontWeight.w600),
      ),
    );
  }
}
