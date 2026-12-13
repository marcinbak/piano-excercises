import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/score_playback/domain/playback_models.dart';
import 'package:piano_exercises/features/score_playback/state/score_playback_state.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact Play/Stop, Output target (`Auto`/`Speaker`/`Piano`), and Tempo controls.
class ScorePlaybackControls extends ConsumerWidget {
  const ScorePlaybackControls({
    super.key,
    required this.isPlaying,
    required this.hasPlayableNotes,
    required this.onPlay,
    required this.onStop,
    this.keyPrefix = 'playback',
    this.showSpeedChip = true,
  });

  final bool isPlaying;
  final bool hasPlayableNotes;
  final VoidCallback onPlay;
  final VoidCallback onStop;
  final String keyPrefix;
  final bool showSpeedChip;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final outputMode = ref.watch(playbackOutputModeProvider);
    final hasMidi = ref.watch(connectedMidiDevicesProvider).isNotEmpty;
    final speed = ref.watch(playbackSpeedProvider);
    final resolvedTarget = outputMode.resolveTarget(hasConnectedMidi: hasMidi);
    final pianoBlocked = outputMode == PlaybackOutputMode.piano && !hasMidi;
    final canTriggerPlay = hasPlayableNotes && !pianoBlocked;
    final playEnabled = isPlaying || canTriggerPlay;

    final outputIcon = switch (resolvedTarget) {
      PlaybackTarget.midiPiano => Icons.piano_rounded,
      PlaybackTarget.deviceAudio => Icons.volume_up_rounded,
    };
    final outputTooltip = switch (outputMode) {
      PlaybackOutputMode.auto =>
        hasMidi
            ? 'Output: Auto (Connected Piano)'
            : 'Output: Auto (Device Speaker)',
      PlaybackOutputMode.piano =>
        hasMidi
            ? 'Output: Connected Piano (MIDI)'
            : 'Output: Piano (Disconnected)',
      PlaybackOutputMode.device => 'Output: Device Speaker',
    };

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        DecoratedBox(
          decoration: playEnabled && !disableAnimations
              ? BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: tokens.playheadGlow,
                      blurRadius: isPlaying ? 12 : 6,
                      spreadRadius: isPlaying ? 1 : 0,
                    ),
                  ],
                )
              : const BoxDecoration(),
          child: IconButton(
            key: ValueKey<String>('$keyPrefix-play-stop-button'),
            tooltip: isPlaying
                ? 'Stop playback'
                : (pianoBlocked
                      ? 'Connect MIDI piano or switch output'
                      : 'Play score'),
            style: IconButton.styleFrom(
              backgroundColor: playEnabled
                  ? tokens.accentPrimary
                  : tokens.elevated,
              foregroundColor: playEnabled
                  ? tokens.onAccent
                  : tokens.textMuted.withValues(alpha: 0.5),
              minimumSize: const Size(38, 38),
              padding: EdgeInsets.zero,
            ),
            icon: Icon(
              isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
              size: 22,
            ),
            onPressed: isPlaying ? onStop : (canTriggerPlay ? onPlay : null),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        ActionChip(
          key: ValueKey<String>('$keyPrefix-output-mode-chip'),
          tooltip: outputTooltip,
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: tokens.elevated,
          side: BorderSide(color: tokens.borderSubtle.withValues(alpha: 0.35)),
          avatar: Icon(outputIcon, size: 15, color: tokens.accentPrimary),
          label: Text(
            outputMode.label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: tokens.textPrimary),
          ),
          onPressed: () =>
              ref.read(playbackOutputModeProvider.notifier).cycleMode(),
        ),
        if (showSpeedChip) ...<Widget>[
          const SizedBox(width: AppSpacing.xs + 2),
          ActionChip(
            key: ValueKey<String>('$keyPrefix-speed-chip'),
            tooltip: 'Playback speed',
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: tokens.elevated,
            side: BorderSide(
              color: tokens.borderSubtle.withValues(alpha: 0.35),
            ),
            label: Text(
              _formatSpeed(speed),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: tokens.textPrimary,
                fontFamily: AppFontFamilies.mono,
                fontFamilyFallback: AppFontFamilies.monoFallback,
              ),
            ),
            onPressed: () =>
                ref.read(playbackSpeedProvider.notifier).cycleSpeed(),
          ),
        ],
      ],
    );
  }

  static String _formatSpeed(double speed) {
    if (speed == 1.0) {
      return '1x';
    }
    return '${speed}x';
  }
}
