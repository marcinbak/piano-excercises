import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/drill/state/drill_providers.dart';
import 'package:piano_exercises/features/drill/ui/drill_header_bar.dart';
import 'package:piano_exercises/features/drill/ui/drill_mini_keyboard.dart';
import 'package:piano_exercises/features/drill/ui/grand_staff_card.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/progression/progression.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Primary sight-reading drill screen displaying grand staff and BLE-MIDI feedback.
class DrillScreen extends ConsumerStatefulWidget {
  const DrillScreen({super.key, this.showStageSelector = false});

  final bool showStageSelector;

  @override
  ConsumerState<DrillScreen> createState() => _DrillScreenState();
}

class _DrillScreenState extends ConsumerState<DrillScreen> {
  bool _wasPausedBeforeMidi = false;

  @override
  Widget build(BuildContext context) {
    final sessionState = ref.watch(drillControllerProvider);
    final progression = ref.watch(progressionControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.showStageSelector
              ? 'Sight-Reading Drill'
              : 'Stage ${progression.activeStage.id.number} · ${progression.activeStage.title}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: <Widget>[
          MidiStatusActionButton(
            onBeforeOpen: () {
              final drill = ref.read(drillControllerProvider.notifier);
              _wasPausedBeforeMidi = drill.isPaused;
              drill.setPaused(true);
            },
            onAfterClose: () {
              if (!mounted || _wasPausedBeforeMidi) {
                return;
              }
              ref.read(drillControllerProvider.notifier).setPaused(false);
            },
          ),
          IconButton(
            key: const ValueKey<String>('drill-reset-button'),
            onPressed: () =>
                ref.read(drillControllerProvider.notifier).resetSession(),
            tooltip: 'Reset session',
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showMiniKeyboard = constraints.maxHeight >= 460;
            return CustomScrollView(
              slivers: <Widget>[
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.lg,
                      AppSpacing.sm,
                      AppSpacing.lg,
                      AppSpacing.md,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (widget.showStageSelector) ...<Widget>[
                          DrillStageSelector(
                            progression: progression,
                            onSelectStage: (stageId) => ref
                                .read(progressionControllerProvider.notifier)
                                .selectStage(stageId),
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        DrillStatsBar(
                          progression: progression,
                          lastResult: sessionState.lastResult,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 200),
                            child: GrandStaffCard(
                              targetNote: sessionState.targetNote,
                              wrongPlayedNotes: sessionState.wrongPlayedNotes,
                              isTargetCorrect: sessionState.isShowingCorrect,
                            ),
                          ),
                        ),
                        if (showMiniKeyboard) ...[
                          const SizedBox(height: AppSpacing.md),
                          DrillMiniKeyboard(
                            lastResult: sessionState.lastResult,
                          ),
                        ],
                        const SizedBox(height: AppSpacing.md),
                        DrillFeedbackBanner(
                          lastResult: sessionState.lastResult,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
