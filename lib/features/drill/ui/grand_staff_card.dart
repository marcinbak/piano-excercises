import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/drill/ui/grand_staff_painter.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Hero grand-staff container with warm Midnight Conservatory spotlight framing.
class GrandStaffCard extends StatelessWidget {
  const GrandStaffCard({
    super.key,
    required this.targetNote,
    required this.wrongPlayedNotes,
    this.isTargetCorrect = false,
  });

  final StaffNote targetNote;
  final List<StaffNote> wrongPlayedNotes;
  final bool isTargetCorrect;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    final spotlightCenter = Color.alphaBlend(
      isTargetCorrect
          ? tokens.hitHaloGlow.withValues(alpha: 0.22)
          : tokens.spotlightGlow,
      tokens.scoreSurface,
    );

    return Container(
      key: const ValueKey<String>('grand-staff-card'),
      decoration: BoxDecoration(
        color: tokens.scoreSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(
          color: isTargetCorrect
              ? tokens.success.withValues(alpha: 0.45)
              : tokens.borderSubtle.withValues(alpha: 0.35),
        ),
        gradient: disableAnimations
            ? null
            : RadialGradient(
                center: Alignment.center,
                radius: 0.9,
                colors: <Color>[spotlightCenter, tokens.scoreSurface],
              ),
      ),
      child: Semantics(
        label: 'Grand staff displaying target note',
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: SizedBox.expand(
            child: CustomPaint(
              painter: GrandStaffPainter(
                targetNote: targetNote,
                wrongPlayedNotes: wrongPlayedNotes,
                inkColor: tokens.notationInk,
                errorColor: tokens.error,
                staffLineColor: tokens.notationStaffLine,
                isTargetCorrect: isTargetCorrect,
                successColor: tokens.success,
                hitHaloColor: disableAnimations ? null : tokens.hitHaloGlow,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
