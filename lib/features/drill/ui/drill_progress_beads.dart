import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Tactile horizontal bead trail visualizing mastery progress for a drill.
class DrillProgressBeads extends StatelessWidget {
  const DrillProgressBeads({
    super.key,
    required this.completedCount,
    this.total = 10,
    this.isMastered = false,
    this.beadSize = 9,
    this.spacing = 6,
  });

  final int completedCount;
  final int total;
  final bool isMastered;
  final double beadSize;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final clamped = completedCount.clamp(0, total);
    final fillColor = isMastered ? tokens.success : tokens.accentPrimary;
    final glowColor = isMastered ? tokens.hitHaloGlow : tokens.playheadGlow;
    final semanticsLabel = isMastered
        ? 'Mastered ($clamped of $total)'
        : '$clamped of $total correct hits';

    return Semantics(
      label: semanticsLabel,
      child: ExcludeSemantics(
        child: Wrap(
          spacing: spacing,
          runSpacing: spacing,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            for (var i = 0; i < total; i += 1)
              _buildBead(
                filled: isMastered || i < clamped,
                highlightGlow:
                    !disableAnimations &&
                    (isMastered || (clamped > 0 && i == clamped - 1)),
                fillColor: fillColor,
                glowColor: glowColor,
                tokens: tokens,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildBead({
    required bool filled,
    required bool highlightGlow,
    required Color fillColor,
    required Color glowColor,
    required AppSemanticColors tokens,
  }) {
    return Container(
      width: beadSize,
      height: beadSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? fillColor : tokens.elevated,
        border: Border.all(
          color: filled
              ? fillColor
              : tokens.borderSubtle.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: filled && highlightGlow
            ? <BoxShadow>[
                BoxShadow(color: glowColor, blurRadius: 6, spreadRadius: 0.5),
              ]
            : null,
      ),
    );
  }
}
