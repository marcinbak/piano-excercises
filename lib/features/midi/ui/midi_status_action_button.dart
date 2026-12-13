import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/midi/state/midi_session_providers.dart';
import 'package:piano_exercises/features/midi/ui/midi_connection_screen.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact AppBar status pill displaying live BLE-MIDI connection and opening setup.
class MidiStatusActionButton extends ConsumerStatefulWidget {
  const MidiStatusActionButton({
    super.key,
    this.onBeforeOpen,
    this.onAfterClose,
  });

  final VoidCallback? onBeforeOpen;
  final VoidCallback? onAfterClose;

  @override
  ConsumerState<MidiStatusActionButton> createState() =>
      _MidiStatusActionButtonState();
}

class _MidiStatusActionButtonState
    extends ConsumerState<MidiStatusActionButton> {
  // Prevent duplicate route pushes when tapped twice before frame navigation settles.
  bool _isOpening = false;

  @override
  Widget build(BuildContext context) {
    final connectedDevices = ref.watch(connectedMidiDevicesProvider);
    final tokens = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final isConnected = connectedDevices.isNotEmpty;

    final label = switch (connectedDevices.length) {
      0 => 'MIDI',
      1 => connectedDevices.first.name,
      final count => 'MIDI ($count)',
    };
    final semanticsLabel = switch (connectedDevices.length) {
      0 => 'BLE-MIDI disconnected. Open connection setup.',
      1 => 'BLE-MIDI connected to ${connectedDevices.first.name}.',
      final count => 'BLE-MIDI connected to $count devices.',
    };

    final dotColor = isConnected
        ? tokens.success
        : tokens.textMuted.withValues(alpha: 0.65);
    final borderColor = isConnected
        ? tokens.success.withValues(alpha: 0.45)
        : tokens.borderSubtle.withValues(alpha: 0.4);

    return Semantics(
      button: true,
      label: semanticsLabel,
      child: Tooltip(
        message: semanticsLabel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
          child: TextButton(
            key: const ValueKey<String>('midi-status-button'),
            onPressed: () => unawaited(_openConnectionScreen()),
            style: TextButton.styleFrom(
              backgroundColor: tokens.surface,
              foregroundColor: isConnected
                  ? tokens.textPrimary
                  : tokens.textMuted,
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.padded,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs + 2,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                side: BorderSide(color: borderColor),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                    boxShadow: isConnected && !disableAnimations
                        ? <BoxShadow>[
                            BoxShadow(
                              color: tokens.hitHaloGlow,
                              blurRadius: 6,
                              spreadRadius: 1,
                            ),
                          ]
                        : null,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm - 2),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: isConnected
                          ? tokens.textPrimary
                          : tokens.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openConnectionScreen() async {
    if (_isOpening) {
      return;
    }
    _isOpening = true;
    try {
      widget.onBeforeOpen?.call();
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => const MidiConnectionScreen()),
      );
    } finally {
      _isOpening = false;
      widget.onAfterClose?.call();
    }
  }
}
