import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/drill/domain/drill_session.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Decorative live 4-octave (C2–C6) mini-piano strip reflecting struck MIDI keys.
///
/// Never highlights the target note before the user plays, preserving sight-reading integrity.
class DrillMiniKeyboard extends StatelessWidget {
  const DrillMiniKeyboard({super.key, required this.lastResult});

  final DrillAttemptResult? lastResult;

  static const int _minMidi = 36; // C2
  static const int _maxMidi = 84; // C6

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final result = lastResult;

    final highlightedNotes = <int>{};
    Color highlightColor = tokens.accentPrimary;
    if (result != null) {
      switch (result.status) {
        case DrillFeedbackStatus.correct:
          for (final note in result.playedNotes) {
            highlightedNotes.add(note.number);
          }
          highlightColor = result.wasCleanFirstTry
              ? tokens.success
              : tokens.accentPrimary;
        case DrillFeedbackStatus.wrongSingleNote:
        case DrillFeedbackStatus.multipleNotesPlayed:
          for (final note in result.playedNotes) {
            highlightedNotes.add(note.number);
          }
          highlightColor = tokens.error;
        case DrillFeedbackStatus.idle:
          break;
      }
    }

    return ExcludeSemantics(
      child: Container(
        key: const ValueKey<String>('drill-mini-keyboard'),
        height: 48,
        decoration: BoxDecoration(
          color: tokens.scoreSurface,
          borderRadius: BorderRadius.circular(AppRadii.control),
          border: Border.all(
            color: tokens.borderSubtle.withValues(alpha: 0.35),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          painter: _MiniKeyboardPainter(
            minMidi: _minMidi,
            maxMidi: _maxMidi,
            highlightedNotes: highlightedNotes,
            highlightColor: highlightColor,
            whiteKeyColor: tokens.surface,
            blackKeyColor: tokens.canvas,
            keyBorderColor: tokens.borderSubtle.withValues(alpha: 0.35),
            glowEnabled: !disableAnimations,
          ),
        ),
      ),
    );
  }
}

class _MiniKeyboardPainter extends CustomPainter {
  const _MiniKeyboardPainter({
    required this.minMidi,
    required this.maxMidi,
    required this.highlightedNotes,
    required this.highlightColor,
    required this.whiteKeyColor,
    required this.blackKeyColor,
    required this.keyBorderColor,
    required this.glowEnabled,
  });

  final int minMidi;
  final int maxMidi;
  final Set<int> highlightedNotes;
  final Color highlightColor;
  final Color whiteKeyColor;
  final Color blackKeyColor;
  final Color keyBorderColor;
  final bool glowEnabled;

  static const Set<int> _blackPitchClasses = <int>{1, 3, 6, 8, 10};

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }

    final whiteNotes = <int>[];
    for (var midi = minMidi; midi <= maxMidi; midi += 1) {
      if (!_blackPitchClasses.contains(midi % 12)) {
        whiteNotes.add(midi);
      }
    }
    if (whiteNotes.isEmpty) {
      return;
    }

    final whiteWidth = size.width / whiteNotes.length;
    final whiteFill = Paint()..color = whiteKeyColor;
    final borderPaint = Paint()
      ..color = keyBorderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    // 1. White keys
    for (var i = 0; i < whiteNotes.length; i += 1) {
      final midi = whiteNotes[i];
      final rect = Rect.fromLTWH(i * whiteWidth, 0, whiteWidth, size.height);
      final isHighlighted = highlightedNotes.contains(midi);
      canvas.drawRect(
        rect,
        isHighlighted ? (Paint()..color = highlightColor) : whiteFill,
      );
      canvas.drawRect(rect, borderPaint);
      if (isHighlighted && glowEnabled) {
        canvas.drawRect(
          rect.inflate(1.5),
          Paint()
            ..color = highlightColor.withValues(alpha: 0.35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
      }
    }

    // 2. Black keys overlaid between adjacent white keys
    final blackWidth = whiteWidth * 0.64;
    final blackHeight = size.height * 0.60;
    final blackFill = Paint()..color = blackKeyColor;
    var whiteIndex = 0;
    for (var midi = minMidi; midi <= maxMidi; midi += 1) {
      if (!_blackPitchClasses.contains(midi % 12)) {
        whiteIndex += 1;
        continue;
      }
      final left = (whiteIndex * whiteWidth) - (blackWidth / 2);
      final rrect = RRect.fromRectAndCorners(
        Rect.fromLTWH(left, 0, blackWidth, blackHeight),
        bottomLeft: const Radius.circular(2),
        bottomRight: const Radius.circular(2),
      );
      final isHighlighted = highlightedNotes.contains(midi);
      canvas.drawRRect(
        rrect,
        isHighlighted ? (Paint()..color = highlightColor) : blackFill,
      );
      canvas.drawRRect(rrect, borderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniKeyboardPainter oldDelegate) {
    return oldDelegate.highlightColor != highlightColor ||
        oldDelegate.whiteKeyColor != whiteKeyColor ||
        oldDelegate.blackKeyColor != blackKeyColor ||
        oldDelegate.glowEnabled != glowEnabled ||
        oldDelegate.highlightedNotes.length != highlightedNotes.length ||
        !oldDelegate.highlightedNotes.containsAll(highlightedNotes);
  }
}
