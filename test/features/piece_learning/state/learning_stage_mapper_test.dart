import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';

void main() {
  test('every StageLadderBuilder stage maps cleanly via ScoreSimplifier with distinct non-empty playable slices', () {
    const parser = MusicXmlScoreParser();
    final bytes = Uint8List.fromList(
      File('test/fixtures/polyphonic_grand_staff.musicxml').readAsBytesSync(),
    );
    final rawScore = parser.parseBytes(bytes, fileName: 'poly.musicxml').score;
    final piece = Piece(
      id: 'p1',
      title: 'Polyphonic Study',
      artist: 'Test',
      scale: rawScore.scale,
      variants: <ScoreVariant>[
        ScoreVariant(
          id: 'v1',
          pieceId: 'p1',
          difficultyTier: DifficultyTier.intermediate,
          label: 'Original',
          fileName: 'poly.musicxml',
          storedRelativePath: 'scores/v1.musicxml',
          importedAtMs: 1,
        ),
      ],
    );

    final stages = StageLadderBuilder.build(
      LearningStageMapper.toVariantInputs(piece, {'v1': rawScore}),
    );
    expect(stages.length, greaterThanOrEqualTo(3));

    final distinctFingerprints = <String>{};
    for (final stage in stages) {
      final simplified = LearningStageMapper.resolveStageScore(rawScore, stage);
      final handMode = LearningStageMapper.toHandMode(stage.handScope);
      for (final section in stage.sections) {
        final count = LearningStageMapper.countPlayableSlicesInSection(
          simplified,
          handMode,
          section,
        );
        expect(
          count,
          greaterThan(0),
          reason: '${stage.title} ${section.label}',
        );
      }
      final fp = simplified.slices
          .map(
            (s) => ScorePracticeNavigator.requiredNotesFor(
              s,
              handMode,
            ).map((n) => n.midiNote.number).join(','),
          )
          .join('|');
      expect(
        distinctFingerprints.add(fp),
        isTrue,
        reason: 'Stage ${stage.title} duplicated playable notes.',
      );
    }
  });
}
