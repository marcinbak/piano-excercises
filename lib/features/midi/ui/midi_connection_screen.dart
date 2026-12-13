import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/midi/domain/midi_device_info.dart';
import 'package:piano_exercises/features/midi/domain/midi_repository.dart';
import 'package:piano_exercises/features/midi/state/midi_providers.dart';
import 'package:piano_exercises/features/midi/ui/midi_device_tile.dart';
import 'package:piano_exercises/features/midi/ui/midi_input_check_card.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Production BLE-MIDI discovery, device pairing, and live input-check screen.
class MidiConnectionScreen extends ConsumerStatefulWidget {
  const MidiConnectionScreen({super.key});

  @override
  ConsumerState<MidiConnectionScreen> createState() =>
      _MidiConnectionScreenState();
}

class _MidiConnectionScreenState extends ConsumerState<MidiConnectionScreen> {
  MidiScanController? _scanController;

  @override
  void initState() {
    super.initState();
    _scanController = ref.read(midiScanControllerProvider.notifier);
  }

  @override
  void dispose() {
    _scanController?.stopScanIfActive();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final bluetoothAsync = ref.watch(midiBluetoothStatusProvider);
    final devicesAsync = ref.watch(midiDevicesProvider);
    final scanState = ref.watch(midiScanControllerProvider);
    final noteLog = ref.watch(midiNoteLogProvider);
    final controller = ref.read(midiScanControllerProvider.notifier);
    _scanController = controller;

    final btStatus = bluetoothAsync.value ?? MidiBluetoothStatus.unknown;

    return Scaffold(
      appBar: AppBar(title: const Text('BLE-MIDI Connection')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: <Widget>[
            _ControlBar(
              bluetoothStatus: btStatus,
              isScanning: scanState.isScanning,
              onStartScan: () => unawaited(controller.startScan()),
              onStopScan: () => unawaited(controller.stopScan()),
            ),
            if (scanState.isScanning) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.pill),
                child: LinearProgressIndicator(
                  key: const ValueKey<String>('midi-scan-progress'),
                  minHeight: 3,
                  backgroundColor: tokens.elevated,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    tokens.accentPrimary,
                  ),
                ),
              ),
            ],
            if (scanState.errorMessage != null) ...<Widget>[
              const SizedBox(height: AppSpacing.md),
              _ErrorBanner(
                message: scanState.errorMessage!,
                onDismiss: controller.dismissError,
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              'MIDI Devices',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            ..._buildDeviceEntries(
              context: context,
              devicesAsync: devicesAsync,
              connectingDeviceId: scanState.connectingDeviceId,
              onConnect: (device) => unawaited(controller.connect(device)),
              onDisconnect: (device) =>
                  unawaited(controller.disconnect(device)),
            ),
            const SizedBox(height: AppSpacing.lg),
            MidiInputCheckCard(
              latestEvent: noteLog.isEmpty ? null : noteLog.first.event,
              onClear: ref.read(midiNoteLogProvider.notifier).clear,
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildDeviceEntries({
    required BuildContext context,
    required AsyncValue<List<MidiDeviceInfo>> devicesAsync,
    required String? connectingDeviceId,
    required ValueChanged<MidiDeviceInfo> onConnect,
    required ValueChanged<MidiDeviceInfo> onDisconnect,
  }) {
    final tokens = context.semanticColors;
    return devicesAsync.when(
      loading: () => const <Widget>[
        Padding(
          padding: EdgeInsets.symmetric(vertical: AppSpacing.xxl),
          child: Center(child: CircularProgressIndicator()),
        ),
      ],
      error: (error, _) => <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
          child: Center(child: Text('Could not load MIDI devices: $error')),
        ),
      ],
      data: (devices) {
        if (devices.isEmpty) {
          return <Widget>[
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              decoration: BoxDecoration(
                color: tokens.surface,
                borderRadius: BorderRadius.circular(AppRadii.card),
                border: Border.all(
                  color: tokens.borderSubtle.withValues(alpha: 0.32),
                ),
              ),
              child: Column(
                children: <Widget>[
                  Icon(
                    Icons.bluetooth_searching_rounded,
                    size: 28,
                    color: tokens.accentPrimary,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'No MIDI devices found.\nTurn on your BLE-MIDI piano and tap Scan.',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: tokens.textMuted),
                  ),
                ],
              ),
            ),
          ];
        }
        return <Widget>[
          for (final device in devices)
            MidiDeviceTile(
              device: device,
              isBusyConnecting: connectingDeviceId == device.id,
              onConnect: () => onConnect(device),
              onDisconnect: () => onDisconnect(device),
            ),
        ];
      },
    );
  }
}

class _ControlBar extends StatelessWidget {
  const _ControlBar({
    required this.bluetoothStatus,
    required this.isScanning,
    required this.onStartScan,
    required this.onStopScan,
  });

  final MidiBluetoothStatus bluetoothStatus;
  final bool isScanning;
  final VoidCallback onStartScan;
  final VoidCallback onStopScan;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.md,
      runSpacing: AppSpacing.sm,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        _BluetoothStatusPill(status: bluetoothStatus),
        if (isScanning)
          OutlinedButton.icon(
            onPressed: onStopScan,
            icon: const Icon(Icons.stop_rounded),
            label: const Text('Stop'),
          )
        else
          FilledButton.icon(
            onPressed: onStartScan,
            icon: const Icon(Icons.bluetooth_searching_rounded),
            label: const Text('Scan'),
          ),
      ],
    );
  }
}

class _BluetoothStatusPill extends StatelessWidget {
  const _BluetoothStatusPill({required this.status});

  final MidiBluetoothStatus status;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final (
      String label,
      IconData icon,
      Color bg,
      Color border,
      Color fg,
    ) = switch (status) {
      MidiBluetoothStatus.poweredOn => (
        'Bluetooth On',
        Icons.bluetooth_connected_rounded,
        tokens.success.withValues(alpha: 0.14),
        tokens.success.withValues(alpha: 0.45),
        tokens.success,
      ),
      MidiBluetoothStatus.poweredOff => (
        'Bluetooth Off',
        Icons.bluetooth_disabled_rounded,
        tokens.error.withValues(alpha: 0.14),
        tokens.error.withValues(alpha: 0.45),
        tokens.error,
      ),
      MidiBluetoothStatus.unauthorized => (
        'Permission Denied',
        Icons.lock_outline_rounded,
        tokens.error.withValues(alpha: 0.14),
        tokens.error.withValues(alpha: 0.45),
        tokens.error,
      ),
      MidiBluetoothStatus.unsupported => (
        'BLE Unsupported',
        Icons.block_rounded,
        tokens.surface,
        tokens.borderSubtle.withValues(alpha: 0.35),
        tokens.textMuted,
      ),
      MidiBluetoothStatus.unknown => (
        'Bluetooth Unknown',
        Icons.bluetooth_rounded,
        tokens.surface,
        tokens.borderSubtle.withValues(alpha: 0.35),
        tokens.textMuted,
      ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: AppSpacing.xs + 2),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message, required this.onDismiss});

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Container(
      decoration: BoxDecoration(
        color: tokens.error.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: tokens.error.withValues(alpha: 0.45)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, color: tokens.error, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.error),
            ),
          ),
          IconButton(
            onPressed: onDismiss,
            tooltip: 'Dismiss error',
            icon: Icon(Icons.close_rounded, color: tokens.error, size: 18),
          ),
        ],
      ),
    );
  }
}
