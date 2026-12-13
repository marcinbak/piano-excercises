import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/drill/ui/drill_progress_beads.dart';
import 'package:piano_exercises/features/progression/progression.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Descriptor for a dynamically generated drill (e.g. spawned from learning a piece).
final class DynamicDrillItem {
  const DynamicDrillItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.completedCount,
    required this.totalCount,
    required this.isMastered,
    required this.onOpen,
  });

  final String id;
  final String title;
  final String subtitle;
  final int completedCount;
  final int totalCount;
  final bool isMastered;
  final VoidCallback onOpen;
}

/// Drills tab hub listing curriculum stages (with mastery beads) and future piece drills.
class DrillsHubScreen extends ConsumerWidget {
  const DrillsHubScreen({
    super.key,
    required this.onOpenStage,
    this.appBarActions = const <Widget>[],
    this.pieceDrills = const <DynamicDrillItem>[],
  });

  final ValueChanged<StageId> onOpenStage;
  final List<Widget> appBarActions;
  final List<DynamicDrillItem> pieceDrills;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progression = ref.watch(progressionControllerProvider);
    final activeStage = progression.activeStage;
    final activeStats = progression.statsFor(activeStage.id);
    final criteria = progression.criteria;
    final activeMastered = criteria.isSatisfiedBy(activeStats);

    return Scaffold(
      appBar: AppBar(title: const Text('Drills'), actions: appBarActions),
      body: SafeArea(
        child: ListView(
          key: const ValueKey<String>('drills-hub-list'),
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: <Widget>[
            _ContinueDrillCard(
              stage: activeStage,
              stats: activeStats,
              criteria: criteria,
              isMastered: activeMastered,
              onStart: () => _launchStage(ref, activeStage.id),
            ),
            if (pieceDrills.isNotEmpty) ...<Widget>[
              const SizedBox(height: AppSpacing.xl),
              const _SectionHeading(title: 'From Your Pieces'),
              const SizedBox(height: AppSpacing.sm),
              for (final item in pieceDrills) _DynamicDrillCard(item: item),
            ],
            const SizedBox(height: AppSpacing.xl),
            const _SectionHeading(title: 'Sight-Reading Curriculum'),
            const SizedBox(height: AppSpacing.sm),
            for (final stage in ProgressionCatalog.stages)
              _StageDrillCard(
                stage: stage,
                stats: progression.statsFor(stage.id),
                criteria: criteria,
                isActive: progression.activeStageId == stage.id,
                isUnlocked: progression.isUnlocked(stage.id),
                onTap: () => _launchStage(ref, stage.id),
              ),
          ],
        ),
      ),
    );
  }

  void _launchStage(WidgetRef ref, StageId stageId) {
    ref.read(progressionControllerProvider.notifier).selectStage(stageId);
    onOpenStage(stageId);
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Text(
      title.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: tokens.textMuted, letterSpacing: 0.9),
    );
  }
}

class _ContinueDrillCard extends StatelessWidget {
  const _ContinueDrillCard({
    required this.stage,
    required this.stats,
    required this.criteria,
    required this.isMastered,
    required this.onStart,
  });

  final ProgressionStage stage;
  final StageAttemptStats stats;
  final StageMasteryCriteria criteria;
  final bool isMastered;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final accuracyPct = (stats.accuracy * 100).round();

    return Container(
      key: const ValueKey<String>('drills-continue-card'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.accentPrimary.withValues(alpha: 0.45)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onStart,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'CONTINUE PRACTICE',
                            style: textTheme.labelSmall?.copyWith(
                              color: tokens.accentPrimary,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            'Stage ${stage.id.number}: ${stage.title}',
                            style: textTheme.titleLarge,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    FilledButton.icon(
                      key: const ValueKey<String>('drills-continue-button'),
                      onPressed: onStart,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Practice'),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                DrillProgressBeads(
                  completedCount: stats.correctAttempts,
                  total: criteria.minAttempts,
                  isMastered: isMastered,
                  beadSize: 10,
                  spacing: 7,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '$accuracyPct% acc · Best streak ${stats.bestStreak}/${criteria.minStreak}',
                  style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StageDrillCard extends StatelessWidget {
  const _StageDrillCard({
    required this.stage,
    required this.stats,
    required this.criteria,
    required this.isActive,
    required this.isUnlocked,
    required this.onTap,
  });

  final ProgressionStage stage;
  final StageAttemptStats stats;
  final StageMasteryCriteria criteria;
  final bool isActive;
  final bool isUnlocked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final isMastered = criteria.isSatisfiedBy(stats);
    final accuracyPct = (stats.accuracy * 100).round();

    final badgeColor = isMastered
        ? tokens.success
        : isActive
        ? tokens.accentPrimary
        : tokens.textMuted;

    return Container(
      key: ValueKey<String>('drill-hub-stage-${stage.id.number}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: isActive
              ? tokens.accentPrimary.withValues(alpha: 0.45)
              : tokens.borderSubtle.withValues(alpha: 0.35),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md + 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.45),
                    ),
                  ),
                  child: isMastered
                      ? Icon(Icons.check_rounded, size: 18, color: badgeColor)
                      : Text(
                          '${stage.id.number}',
                          style: textTheme.labelLarge?.copyWith(
                            color: badgeColor,
                            fontFamily: AppFontFamilies.mono,
                            fontFamilyFallback: AppFontFamilies.monoFallback,
                          ),
                        ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              stage.title,
                              style: textTheme.titleMedium?.copyWith(
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          _StageStatusBadge(
                            isMastered: isMastered,
                            isActive: isActive,
                            isUnlocked: isUnlocked,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _stageScopeLabel(stage),
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm + 2),
                      DrillProgressBeads(
                        completedCount: stats.correctAttempts,
                        total: criteria.minAttempts,
                        isMastered: isMastered,
                      ),
                      const SizedBox(height: AppSpacing.xs + 2),
                      Text(
                        stats.attempts == 0
                            ? 'Not started · ${criteria.minAttempts} hits to master'
                            : '$accuracyPct% acc · Best ${stats.bestStreak}/${criteria.minStreak}',
                        style: textTheme.bodySmall?.copyWith(
                          color: tokens.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                Icon(Icons.chevron_right_rounded, color: tokens.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _stageScopeLabel(ProgressionStage stage) {
    return switch (stage.id) {
      StageId.stage1 => 'C3, C4, C5 across treble & bass',
      StageId.stage2 => 'All C anchors from C2 to C6',
      StageId.stage3 => 'C anchors plus F3 & G4 landmarks',
      StageId.stage4 => 'All natural notes from C2 to C6',
    };
  }
}

class _StageStatusBadge extends StatelessWidget {
  const _StageStatusBadge({
    required this.isMastered,
    required this.isActive,
    required this.isUnlocked,
  });

  final bool isMastered;
  final bool isActive;
  final bool isUnlocked;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    if (isMastered) {
      return _pill(context, 'Mastered', tokens.success);
    }
    if (isActive) {
      return _pill(context, 'Active', tokens.accentPrimary);
    }
    if (!isUnlocked) {
      return Icon(
        Icons.lock_outline_rounded,
        size: 16,
        color: tokens.textMuted.withValues(alpha: 0.7),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _pill(BuildContext context, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
      ),
    );
  }
}

class _DynamicDrillCard extends StatelessWidget {
  const _DynamicDrillCard({required this.item});

  final DynamicDrillItem item;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: ValueKey<String>('drill-hub-dynamic-${item.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.35)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: item.onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(item.title, style: textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  item.subtitle,
                  style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
                ),
                const SizedBox(height: AppSpacing.sm),
                DrillProgressBeads(
                  completedCount: item.completedCount,
                  total: item.totalCount,
                  isMastered: item.isMastered,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
