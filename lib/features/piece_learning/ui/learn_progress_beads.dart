import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact horizontal bead trail displaying section or stage mastery progress.
class LearnProgressBeads extends StatelessWidget {
  const LearnProgressBeads({
    super.key,
    required this.completedCount,
    required this.totalCount,
    this.isMastered = false,
    this.beadSize = 9,
    this.spacing = 6,
  });

  final int completedCount;
  final int totalCount;
  final bool isMastered;
  final double beadSize;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final safeTotal = totalCount < 1 ? 1 : totalCount;
    final clamped = completedCount.clamp(0, safeTotal);
    final fillColor = isMastered ? tokens.success : tokens.accentPrimary;

    return Semantics(
      label: isMastered
          ? 'Mastered ($clamped of $safeTotal)'
          : '$clamped of $safeTotal mastered',
      child: ExcludeSemantics(
        child: Wrap(
          spacing: spacing,
          runSpacing: spacing,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (var i = 0; i < safeTotal; i += 1)
              Container(
                width: beadSize,
                height: beadSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (isMastered || i < clamped)
                      ? fillColor
                      : tokens.elevated,
                  border: Border.all(
                    color: (isMastered || i < clamped)
                        ? fillColor
                        : tokens.borderSubtle.withValues(alpha: 0.45),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
