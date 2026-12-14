import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Error-tinted card shown when a learned piece's catalog entry was removed.
class MissingLearnedPieceCard extends StatelessWidget {
  const MissingLearnedPieceCard({
    super.key,
    required this.pieceId,
    required this.onRemove,
  });

  final String pieceId;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
      key: ValueKey<String>('learn-missing-card-$pieceId'),
      margin: const EdgeInsets.only(bottom: AppSpacing.sm + 2),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: tokens.error.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: tokens.error),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, color: tokens.error),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Score file missing from Library.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.error),
            ),
          ),
          TextButton(
            key: ValueKey<String>('learn-remove-missing-$pieceId'),
            onPressed: onRemove,
            child: const Text('Remove from Learn'),
          ),
        ],
      ),
    );
  }
}

/// Warning-tinted pill displaying the weakest bar range on hub cards.
class LearnWeakSpotBadge extends StatelessWidget {
  const LearnWeakSpotBadge({
    super.key,
    required this.label,
    required this.tokens,
  });

  final String label;
  final AppSemanticColors tokens;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: tokens.warning.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(color: tokens.warning.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: tokens.warning),
      ),
    );
  }
}

/// Formats stored weak bar range (`0`-based) as `Practice Bars X–Y`.
String? formatWeakRangeLabel(LearningPlan plan) {
  final start = plan.weakStartMeasureIndex;
  final end = plan.weakEndMeasureIndex;
  if (start == null || end == null) {
    return null;
  }
  final s = start + 1;
  final e = end + 1;
  return s == e ? 'Practice Bar $s' : 'Practice Bars $s\u2013$e';
}

/// Summarizes stored `activeStageKey` and `activeSectionKey` concisely.
String formatActivePositionSummary(LearningPlan plan) {
  final parts = plan.activeStageKey.split('|');
  var keyLabel = '';
  var voiceLabel = '';
  var handLabel = '';
  for (final part in parts) {
    if (part == 'k:naturalKey') {
      keyLabel = 'White Keys';
    } else if (part.startsWith('v:')) {
      voiceLabel = switch (part.substring(2)) {
        'melodyOnly' => 'Melody',
        'outline' => 'Outline',
        _ => 'Full',
      };
    } else if (part.startsWith('h:')) {
      handLabel = switch (part.substring(2)) {
        'right' => 'RH',
        'left' => 'LH',
        _ => 'Both',
      };
    }
  }
  final stageLabel = <String>[
    if (keyLabel.isNotEmpty) keyLabel,
    if (voiceLabel.isNotEmpty) voiceLabel,
    if (handLabel.isNotEmpty) handLabel,
  ].join(' \u00b7 ');
  final sectionParts = plan.activeSectionKey.split('_');
  if (sectionParts.length == 3) {
    final s = int.tryParse(sectionParts[1]);
    final e = int.tryParse(sectionParts[2]);
    if (s != null && e != null) {
      final barText = s == e ? 'Bar ${s + 1}' : 'Bars ${s + 1}\u2013${e + 1}';
      return stageLabel.isEmpty ? barText : '$stageLabel \u00b7 $barText';
    }
  }
  return stageLabel.isEmpty ? plan.activeMode.label : stageLabel;
}
