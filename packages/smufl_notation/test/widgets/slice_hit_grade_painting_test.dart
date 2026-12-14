import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smufl_notation/smufl_notation.dart';

import '../test_font_loader.dart';

final class _RecordedRRect {
  const _RecordedRRect(this.rrect, this.color);

  final RRect rrect;
  final Color color;
}

final class _HitGradeCanvas implements Canvas {
  final List<_RecordedRRect> rrects = <_RecordedRRect>[];
  final List<Color> lineColors = <Color>[];

  @override
  void drawRRect(RRect rrect, Paint paint) {
    rrects.add(_RecordedRRect(rrect, paint.color));
  }

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) {
    lineColors.add(paint.color);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

NotationScore _threeSliceScore() {
  return NotationScore(
    title: 'Hit Grades',
    measures: <NotationMeasure>[
      NotationMeasure(
        measureNumber: 1,
        beats: 4,
        beatType: 4,
        slices: <NotationSlice>[
          NotationSlice(
            sliceIndex: 0,
            beatDuration: 1.0,
            trebleChord: NotationChord(
              notes: <NotationNote>[
                NotationNote(staffStep: -2, clef: SmuflClef.treble),
              ],
              clef: SmuflClef.treble,
              duration: DurationKind.quarter,
            ),
          ),
          NotationSlice(
            sliceIndex: 1,
            beatDuration: 1.0,
            trebleChord: NotationChord(
              notes: <NotationNote>[
                NotationNote(staffStep: 0, clef: SmuflClef.treble),
              ],
              clef: SmuflClef.treble,
              duration: DurationKind.quarter,
            ),
          ),
          NotationSlice(
            sliceIndex: 2,
            beatDuration: 1.0,
            trebleChord: NotationChord(
              notes: <NotationNote>[
                NotationNote(staffStep: 2, clef: SmuflClef.treble),
              ],
              clef: SmuflClef.treble,
              duration: DurationKind.quarter,
            ),
          ),
        ],
      ),
    ],
  );
}

void main() {
  setUpAll(loadBravuraTestFont);

  group('SliceHitGrade painting & disableAnimations', () {
    test('paints green, amber, red highlights and halo only when animations enabled', () {
      const style = ScoreStyle(
        successColor: Color(0xFF4ADE80),
        warningColor: Color(0xFFFBBF24),
        errorColor: Color(0xFFF87171),
      );
      expect(
        style.copyWith(warningColor: const Color(0xFF123456)).warningColor,
        const Color(0xFF123456),
      );

      final layout = ScoreLayoutEngine.layout(
        score: _threeSliceScore(),
        availableWidth: 420,
        style: style,
      );
      const grades = <int, SliceHitGrade>{
        0: SliceHitGrade.onTime,
        1: SliceHitGrade.offBeat,
        2: SliceHitGrade.missed,
      };

      final animatedCanvas = _HitGradeCanvas();
      final painterAnimated = GrandStaffScorePainter(
        layout: layout,
        sliceHitGrades: grades,
        disableAnimations: false,
      );
      painterAnimated.paint(animatedCanvas, layout.totalSize);

      // Each of the 3 non-active graded slices draws halo + fill = 6 RRects.
      expect(animatedCanvas.rrects, hasLength(6));
      expect(
        animatedCanvas.rrects.map((r) => r.color.toARGB32()),
        containsAll(<int>[
          style.successColor.withValues(alpha: 0.18).toARGB32(),
          style.warningColor.withValues(alpha: 0.18).toARGB32(),
          style.errorColor.withValues(alpha: 0.18).toARGB32(),
        ]),
      );

      // Ledger line on slice 0 (C4 at step -2) is tinted green.
      expect(
        animatedCanvas.lineColors.any(
          (c) => c.toARGB32() == style.successColor.toARGB32(),
        ),
        isTrue,
      );

      // Reduced motion skips outer halo RRects and keeps static 3 fill RRects.
      final staticCanvas = _HitGradeCanvas();
      final painterStatic = GrandStaffScorePainter(
        layout: layout,
        sliceHitGrades: grades,
        disableAnimations: true,
      );
      painterStatic.paint(staticCanvas, layout.totalSize);
      expect(staticCanvas.rrects, hasLength(3));
      expect(painterAnimated.shouldRepaint(painterStatic), isTrue);
      expect(
        painterAnimated.shouldRepaint(
          GrandStaffScorePainter(
            layout: layout,
            sliceHitGrades: const <int, SliceHitGrade>{
              0: SliceHitGrade.onTime,
              1: SliceHitGrade.missed,
            },
          ),
        ),
        isTrue,
      );
    });

    testWidgets(
      'GrandStaffScoreView passes sliceHitGrades and MediaQuery.disableAnimations to painter',
      (tester) async {
        final score = _threeSliceScore();
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 400,
                  height: 300,
                  child: GrandStaffScoreView(
                    score: score,
                    activeSliceIndex: 2,
                    sliceHitGrades: const <int, SliceHitGrade>{
                      0: SliceHitGrade.onTime,
                      1: SliceHitGrade.offBeat,
                    },
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final paint = tester.widget<CustomPaint>(
          find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is GrandStaffScorePainter,
          ),
        );
        final painter = paint.painter! as GrandStaffScorePainter;
        expect(painter.disableAnimations, isTrue);
        expect(painter.sliceHitGrades, const <int, SliceHitGrade>{
          0: SliceHitGrade.onTime,
          1: SliceHitGrade.offBeat,
        });

        final recorder = ui.PictureRecorder();
        painter.paint(Canvas(recorder), painter.layout.totalSize);
        recorder.endRecording().dispose();
      },
    );
  });
}
