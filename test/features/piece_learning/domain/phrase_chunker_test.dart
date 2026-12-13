import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/phrase_chunker.dart';
import 'package:piano_exercises/shared/music/music.dart';

List<ScoreMeasure> _measures(
  int count, {
  Set<int> doubleBarIndices = const {},
}) {
  return <ScoreMeasure>[
    for (var i = 0; i < count; i += 1)
      ScoreMeasure(
        measureNumber: i + 1,
        slices: const <ScoreSlice>[],
        endsWithDoubleBarline: doubleBarIndices.contains(i),
      ),
  ];
}

void main() {
  group('PhraseChunker', () {
    test('chunks 8 bars into 1-4, 5-8, and Stitch 1-8', () {
      final sections = PhraseChunker.chunkMeasures(_measures(8));
      expect(
        sections.map((s) => (s.startMeasureIndex, s.endMeasureIndex, s.kind)),
        [
          (0, 3, LearningSectionKind.phrase),
          (4, 7, LearningSectionKind.phrase),
          (0, 7, LearningSectionKind.stitch),
        ],
      );
      expect(sections[0].label, 'Bars 1–4');
      expect(sections[1].label, 'Bars 5–8');
      expect(sections[2].label, 'Stitch 1–8');
    });

    test('chunks 16 bars into progressive binary stitch tree', () {
      final sections = PhraseChunker.chunkMeasures(_measures(16));
      expect(sections.map((s) => s.label).toList(), [
        'Bars 1–4',
        'Bars 5–8',
        'Stitch 1–8',
        'Bars 9–12',
        'Bars 13–16',
        'Stitch 9–16',
        'Stitch 1–16',
      ]);
    });

    test('splits phrases on MusicXML endsWithDoubleBarline boundaries', () {
      final sections = PhraseChunker.chunkMeasures(
        _measures(7, doubleBarIndices: {1, 4}),
      );
      expect(sections.map((s) => s.label).toList(), [
        'Bars 1–2',
        'Bars 3–5',
        'Stitch 1–5',
        'Bars 6–7',
        'Stitch 1–7',
      ]);
    });

    test(
      'clamps 1-3 bar short pieces to a single phrase section with no stitch',
      () {
        for (final count in [1, 2, 3]) {
          final sections = PhraseChunker.chunkMeasures(_measures(count));
          expect(sections, hasLength(1));
          expect(sections.single.kind, LearningSectionKind.phrase);
          expect(sections.single.startMeasureIndex, 0);
          expect(sections.single.endMeasureIndex, count - 1);
        }
        expect(PhraseChunker.chunkMeasures(const <ScoreMeasure>[]), isEmpty);
      },
    );

    test('reanchorSection clamps out-of-range bounds when score shrinks', () {
      final shrunk = PhraseChunker.chunkMeasures(_measures(5));
      final anchored = PhraseChunker.reanchorSection(
        previousSectionKey: 'p_8_11',
        previousStartMeasure: 9,
        previousEndMeasure: 11,
        sections: shrunk,
        measureCount: 5,
      );
      expect(anchored?.startMeasureIndex, 4);
      expect(anchored?.endMeasureIndex, 4);
      expect(anchored?.label, 'Bar 5');
    });
  });
}
