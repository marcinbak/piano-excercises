import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/midi/domain/midi_device_info.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Displays a discovered MIDI device with its transport badge and connect action.
class MidiDeviceTile extends StatelessWidget {
  const MidiDeviceTile({
    super.key,
    required this.device,
    required this.isBusyConnecting,
    required this.onConnect,
    required this.onDisconnect,
  });

  final MidiDeviceInfo device;
  final bool isBusyConnecting;
  final VoidCallback onConnect;
  final VoidCallback onDisconnect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final showSpinner = device.isConnecting || isBusyConnecting;
    final statusLabel = device.isConnected
        ? '${device.typeLabel} · Connected'
        : showSpinner
        ? '${device.typeLabel} · Connecting...'
        : '${device.typeLabel} · Available';

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: device.isConnected
              ? tokens.success.withValues(alpha: 0.45)
              : tokens.borderSubtle.withValues(alpha: 0.35),
        ),
      ),
      child: ListTile(
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: device.isConnected
                ? tokens.success.withValues(alpha: 0.14)
                : tokens.elevated,
            shape: BoxShape.circle,
          ),
          child: Icon(
            device.isConnected ? Icons.piano_rounded : Icons.bluetooth_rounded,
            size: 20,
            color: device.isConnected ? tokens.success : tokens.textMuted,
          ),
        ),
        title: Text(device.name),
        subtitle: Text(
          statusLabel,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: device.isConnected ? tokens.success : tokens.textMuted,
          ),
        ),
        trailing: showSpinner
            ? SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: tokens.accentPrimary,
                ),
              )
            : device.isConnected
            ? OutlinedButton(
                onPressed: onDisconnect,
                child: const Text('Disconnect'),
              )
            : FilledButton(onPressed: onConnect, child: const Text('Connect')),
      ),
    );
  }
}
