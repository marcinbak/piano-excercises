import 'package:flutter/rendering.dart';

import 'package:smufl_notation/src/layout/score_layout_geometry.dart';
import 'package:smufl_notation/src/layout/score_layout_types.dart';
import 'package:smufl_notation/src/model/notation_model.dart';
import 'package:smufl_notation/src/model/notation_score_model.dart';
import 'package:smufl_notation/src/painting/score_painter_chord_renderer.dart';
import 'package:smufl_notation/src/painting/score_painter_ornaments.dart';
import 'package:smufl_notation/src/painting/score_staff_backdrop_painter.dart';
import 'package:smufl_notation/src/painting/score_wrong_note_painter.dart';
import 'package:smufl_notation/src/painting/smufl_glyph_painter.dart';

/// Viewport-culled `CustomPainter` rendering an [EngravedScoreLayout].
class GrandStaffScorePainter extends CustomPainter {
  const GrandStaffScorePainter({
    required this.layout,
    this.activeSliceIndex,
    this.matchedSliceIndex,
    this.dimmedClef,
    this.activeHand = NotationHandFilter.both,
    this.wrongNoteOverlays = const <WrongNoteOverlay>[],
    this.sliceHitGrades = const <int, SliceHitGrade>{},
    this.disableAnimations = false,
    this.visibleRect,
  });

  final EngravedScoreLayout layout;
  final int? activeSliceIndex;
  final int? matchedSliceIndex;
  final SmuflClef? dimmedClef;
  final NotationHandFilter activeHand;
  final List<WrongNoteOverlay> wrongNoteOverlays;
  final Map<int, SliceHitGrade> sliceHitGrades;
  final bool disableAnimations;
  final Rect? visibleRect;

  SmuflClef? get effectiveDimmedClef => dimmedClef ?? activeHand.dimmedClef;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || layout.systems.isEmpty) {
      return;
    }
    final style = layout.style;
    final cullRect = visibleRect?.inflate(style.staffSpace * 8.0);
    final activePlacement = activeSliceIndex == null
        ? null
        : layout.slicePlacement(activeSliceIndex!);

    for (final system in layout.systems) {
      if (cullRect != null &&
          (system.bottomY < cullRect.top || system.topY > cullRect.bottom)) {
        continue;
      }
      _paintSystemHitGrades(canvas, system, style);
      if (activePlacement != null &&
          activePlacement.system.systemIndex == system.systemIndex) {
        final activeGrade = sliceHitGrades[activeSliceIndex];
        final isActiveMatched =
            matchedSliceIndex != null && activeSliceIndex == matchedSliceIndex;
        final cursorColor = isActiveMatched
            ? style.successColor.withValues(alpha: 0.18)
            : (activeGrade != null
                  ? _gradeColor(style, activeGrade).withValues(alpha: 0.22)
                  : style.cursorColor);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            activePlacement.slice.cursorRect,
            const Radius.circular(4.0),
          ),
          Paint()..color = cursorColor,
        );
      }
      _paintSystem(canvas, system, style);
    }
    _paintOverlays(canvas, style, cullRect);
  }

  void _paintSystemHitGrades(
    Canvas canvas,
    SystemGeometry system,
    ScoreStyle style,
  ) {
    if (sliceHitGrades.isEmpty) {
      return;
    }
    for (final measure in system.measures) {
      for (final slice in measure.slices) {
        if (slice.sliceIndex == activeSliceIndex) {
          continue;
        }
        final grade = sliceHitGrades[slice.sliceIndex];
        if (grade == null) {
          continue;
        }
        final color = _gradeColor(style, grade);
        if (!disableAnimations) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              slice.cursorRect.inflate(2.0),
              const Radius.circular(6.0),
            ),
            Paint()..color = color.withValues(alpha: 0.12),
          );
        }
        canvas.drawRRect(
          RRect.fromRectAndRadius(slice.cursorRect, const Radius.circular(4.0)),
          Paint()..color = color.withValues(alpha: 0.18),
        );
      }
    }
  }

  void _paintOverlays(Canvas canvas, ScoreStyle style, Rect? cullRect) {
    for (final overlay in wrongNoteOverlays) {
      final target = layout.slicePlacement(overlay.sliceIndex);
      if (target == null) {
        continue;
      }
      if (cullRect != null &&
          (target.system.bottomY < cullRect.top ||
              target.system.topY > cullRect.bottom)) {
        continue;
      }
      ScoreWrongNotePainter.paintOverlay(
        canvas: canvas,
        system: target.system,
        slice: target.slice,
        overlay: overlay,
        style: style,
      );
    }
  }

  void _paintSystem(Canvas canvas, SystemGeometry system, ScoreStyle style) {
    final colors = (
      treble: _clefInk(style, SmuflClef.treble),
      bass: _clefInk(style, SmuflClef.bass),
    );
    ScoreStaffBackdropPainter.paintSystemBackdrop(
      canvas: canvas,
      system: system,
      style: style,
      colors: colors,
    );
    for (final measure in system.measures) {
      _paintMeasure(canvas, system, measure, style, colors);
    }
  }

  void _paintMeasure(
    Canvas canvas,
    SystemGeometry system,
    MeasureGeometry measure,
    ScoreStyle style,
    ({Color treble, Color bass}) colors,
  ) {
    _paintMeasureHeader(canvas, system, measure, style, colors);
    _paintMeasureSlices(canvas, system, measure, style, colors);
    _paintMeasureOrnaments(canvas, measure, system.staffSpace, colors);
    ScorePainterChordRenderer.paintRightBarline(
      canvas,
      system,
      measure,
      style,
      system.staffSpace,
    );
  }

  void _paintMeasureHeader(
    Canvas canvas,
    SystemGeometry system,
    MeasureGeometry measure,
    ScoreStyle style,
    ({Color treble, Color bass}) colors,
  ) {
    for (final acc in measure.keyAccidentals) {
      paintSmuflGlyph(
        canvas: canvas,
        glyph: acc.glyph,
        anchor: Offset(acc.centerX, acc.centerY),
        style: style.glyphStyle(
          acc.clef == SmuflClef.treble ? colors.treble : colors.bass,
        ),
      );
    }
    if (measure.showTimeSignature &&
        measure.timeSigCenterX != null &&
        measure.beats != null &&
        measure.beatType != null) {
      ScorePainterOrnaments.paintTimeSignature(
        canvas: canvas,
        system: system,
        measure: measure,
        style: style,
        colors: colors,
      );
    }
  }

  void _paintMeasureSlices(
    Canvas canvas,
    SystemGeometry system,
    MeasureGeometry measure,
    ScoreStyle style,
    ({Color treble, Color bass}) colors,
  ) {
    final sp = system.staffSpace;
    final dimmed = effectiveDimmedClef;
    for (final slice in measure.slices) {
      final isMatched = slice.sliceIndex == matchedSliceIndex;
      final hitGrade = sliceHitGrades[slice.sliceIndex];
      final highlightColor = isMatched
          ? style.successColor
          : (hitGrade != null ? _gradeColor(style, hitGrade) : null);
      ScorePainterChordRenderer.paintChord(
        canvas,
        system,
        slice.trebleChord,
        style,
        highlightColor != null && dimmed != SmuflClef.treble
            ? highlightColor
            : colors.treble,
        isDimmed: dimmed == SmuflClef.treble,
      );
      ScorePainterChordRenderer.paintChord(
        canvas,
        system,
        slice.bassChord,
        style,
        highlightColor != null && dimmed != SmuflClef.bass
            ? highlightColor
            : colors.bass,
        isDimmed: dimmed == SmuflClef.bass,
      );
      ScorePainterChordRenderer.paintRest(
        canvas,
        slice.trebleRest,
        style,
        colors.treble,
        sp,
      );
      ScorePainterChordRenderer.paintRest(
        canvas,
        slice.bassRest,
        style,
        colors.bass,
        sp,
      );
    }
  }

  void _paintMeasureOrnaments(
    Canvas canvas,
    MeasureGeometry measure,
    double sp,
    ({Color treble, Color bass}) colors,
  ) {
    for (final beam in measure.beamGroups) {
      ScorePainterOrnaments.paintBeamGroup(
        canvas: canvas,
        group: beam,
        staffSpace: sp,
        color: beam.clef == SmuflClef.treble ? colors.treble : colors.bass,
      );
    }
    for (final tie in measure.tieArcs) {
      ScorePainterOrnaments.paintTieArc(
        canvas: canvas,
        tie: tie,
        staffSpace: sp,
        color: tie.clef == SmuflClef.treble ? colors.treble : colors.bass,
      );
    }
  }

  Color _clefInk(ScoreStyle style, SmuflClef clef) =>
      effectiveDimmedClef == clef
      ? style.inkColor.withValues(alpha: style.dimmedOpacity)
      : style.inkColor;

  static Color _gradeColor(ScoreStyle style, SliceHitGrade grade) =>
      switch (grade) {
        SliceHitGrade.onTime => style.successColor,
        SliceHitGrade.offBeat => style.warningColor,
        SliceHitGrade.missed => style.errorColor,
      };

  @override
  bool shouldRepaint(covariant GrandStaffScorePainter oldDelegate) {
    return !identical(oldDelegate.layout, layout) ||
        oldDelegate.activeSliceIndex != activeSliceIndex ||
        oldDelegate.matchedSliceIndex != matchedSliceIndex ||
        oldDelegate.dimmedClef != dimmedClef ||
        oldDelegate.activeHand != activeHand ||
        oldDelegate.disableAnimations != disableAnimations ||
        oldDelegate.visibleRect != visibleRect ||
        !_overlaysEqual(oldDelegate.wrongNoteOverlays, wrongNoteOverlays) ||
        !_gradesEqual(oldDelegate.sliceHitGrades, sliceHitGrades);
  }
}

bool _gradesEqual(Map<int, SliceHitGrade> a, Map<int, SliceHitGrade> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (final entry in a.entries) {
    if (b[entry.key] != entry.value) {
      return false;
    }
  }
  return true;
}

bool _overlaysEqual(List<WrongNoteOverlay> a, List<WrongNoteOverlay> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i += 1) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
