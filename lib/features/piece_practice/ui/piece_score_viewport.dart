import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/ui/score_notation_mapper.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';
import 'package:smufl_notation/smufl_notation.dart';

/// Midnight Conservatory grand-staff viewport memoizing [ScoreNotationMapper.mapScore].
class PieceScoreViewport extends StatefulWidget {
  const PieceScoreViewport({
    super.key,
    required this.score,
    this.activeSliceIndex,
    this.matchedSliceIndex,
    this.handMode = HandMode.both,
    this.wrongNoteOverlays = const <WrongNoteOverlay>[],
    this.sliceHitGrades = const <int, SliceHitGrade>{},
    this.countInBeatLabel,
    this.onSliceTapped,
    this.controller,
  });

  final Score score;
  final int? activeSliceIndex;
  final int? matchedSliceIndex;
  final HandMode handMode;
  final List<WrongNoteOverlay> wrongNoteOverlays;
  final Map<int, SliceHitGrade> sliceHitGrades;
  final String? countInBeatLabel;
  final ValueChanged<int>? onSliceTapped;
  final ScrollController? controller;

  @override
  State<PieceScoreViewport> createState() => _PieceScoreViewportState();
}

class _PieceScoreViewportState extends State<PieceScoreViewport> {
  late NotationScore _notationScore;

  @override
  void initState() {
    super.initState();
    _notationScore = ScoreNotationMapper.mapScore(widget.score);
  }

  @override
  void didUpdateWidget(covariant PieceScoreViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.score, widget.score)) {
      _notationScore = ScoreNotationMapper.mapScore(widget.score);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final style = ScoreStyle(
      inkColor: tokens.notationInk,
      staffLineColor: tokens.notationStaffLine,
      cursorColor: tokens.playheadGlow,
      errorColor: tokens.error,
      warningColor: tokens.warning,
      successColor: tokens.success,
      dimmedOpacity: 0.32,
    );

    return Container(
      key: const ValueKey<String>('piece_score_viewport'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.scoreSurface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.32)),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GrandStaffScoreView(
            score: _notationScore,
            style: style,
            activeSliceIndex: widget.activeSliceIndex,
            matchedSliceIndex: widget.matchedSliceIndex,
            activeHand: ScoreNotationMapper.mapHandMode(widget.handMode),
            wrongNoteOverlays: widget.wrongNoteOverlays,
            sliceHitGrades: widget.sliceHitGrades,
            onSliceTapped: widget.onSliceTapped,
            controller: widget.controller,
          ),
          if (widget.countInBeatLabel != null)
            Positioned(
              top: AppSpacing.sm,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    key: const ValueKey<String>('viewport_count_in_badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.xs + 2,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.surface.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(AppRadii.pill),
                      border: Border.all(color: tokens.accentPrimary),
                    ),
                    child: Text(
                      widget.countInBeatLabel!,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: tokens.accentPrimary,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
