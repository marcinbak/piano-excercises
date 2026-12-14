import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/stage_ladder_builder.dart';
import 'package:piano_exercises/shared/music/music.dart';

Score _buildScore({
  required KeySignature key,
  int measureCount = 4,
  int treblePerSlice = 1,
  int bassPerSlice = 1,
  bool onlyTrebleInFirstHalf = false,
}) {
  final measures = <ScoreMeasure>[];
  var sliceIdx = 0;
  for (var m = 0; m < measureCount; m += 1) {
    final trebleCount = treblePerSlice;
    final bassCount = (onlyTrebleInFirstHalf && m < measureCount ~/ 2)
        ? 0
        : bassPerSlice;
    final trebleNotes = <ScoreNote>[
      for (var i = 0; i < trebleCount; i += 1)
        ScoreNote(
          staffNote: StaffNote(
            note: DiatonicNote.values[(m + i) % 7],
            octave: 4,
            clef: Clef.treble,
          ),
          duration: DurationValue(base: NoteBaseDuration.whole),
        ),
    ];
    final bassNotes = <ScoreNote>[
      for (var i = 0; i < bassCount; i += 1)
        ScoreNote(
          staffNote: StaffNote(
            note: DiatonicNote.values[(m + i) % 7],
            octave: 3,
            clef: Clef.bass,
          ),
          duration: DurationValue(base: NoteBaseDuration.whole),
        ),
    ];
    measures.add(
      ScoreMeasure(
        measureNumber: m + 1,
        slices: <ScoreSlice>[
          ScoreSlice(
            sliceIndex: sliceIdx++,
            measureNumber: m + 1,
            beatOffset: const RationalBeats.zero(),
            beatDuration: RationalBeats(4),
            trebleNotes: trebleNotes,
            bassNotes: bassNotes,
          ),
        ],
      ),
    );
  }
  return Score(
    title: 'Ladder Fixture',
    scale: Scale.fromKeySignature(key),
    timeSignature: TimeSignature.common,
    measures: measures,
  );
}

void main() {
  group('StageLadderBuilder', () {
    test('skips White Keys on C/Am and skips Outline when no chords exist', () {
      final stages = StageLadderBuilder.build(<LearningStageVariantInput>[
        LearningStageVariantInput(
          variantId: 'v1',
          difficultyTier: 1,
          variantLabel: 'Simple',
          score: _buildScore(
            key: KeySignature.cMajor,
            treblePerSlice: 1,
            bassPerSlice: 1,
          ),
        ),
      ]);

      expect(
        stages.map((s) => (s.keyMode, s.voiceMode, s.handScope)).toList(),
        const <(LearningKeyMode, LearningVoiceMode, LearningHandScope)>[
          (
            LearningKeyMode.original,
            LearningVoiceMode.melodyOnly,
            LearningHandScope.right,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.full,
            LearningHandScope.left,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.full,
            LearningHandScope.both,
          ),
        ],
      );
    });

    test('includes White Keys first step when fifths != 0 and includes Outline for chords', () {
      final stages = StageLadderBuilder.build(<LearningStageVariantInput>[
        LearningStageVariantInput(
          variantId: 'v1',
          difficultyTier: 3,
          variantLabel: 'Original',
          score: _buildScore(
            key: const KeySignature(2),
            treblePerSlice: 2,
            bassPerSlice: 2,
          ),
        ),
      ]);

      expect(
        stages.map((s) => (s.keyMode, s.voiceMode, s.handScope)).toList(),
        const <(LearningKeyMode, LearningVoiceMode, LearningHandScope)>[
          (
            LearningKeyMode.naturalKey,
            LearningVoiceMode.melodyOnly,
            LearningHandScope.right,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.melodyOnly,
            LearningHandScope.right,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.outline,
            LearningHandScope.both,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.full,
            LearningHandScope.right,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.full,
            LearningHandScope.left,
          ),
          (
            LearningKeyMode.original,
            LearningVoiceMode.full,
            LearningHandScope.both,
          ),
        ],
      );
    });

    test('skips empty-hand stages for treble-only and bass-only scores', () {
      final trebleOnly = StageLadderBuilder.build(<LearningStageVariantInput>[
        LearningStageVariantInput(
          variantId: 'v1',
          difficultyTier: 1,
          variantLabel: 'Melody',
          score: _buildScore(
            key: KeySignature.cMajor,
            treblePerSlice: 1,
            bassPerSlice: 0,
          ),
        ),
      ]);
      expect(trebleOnly, hasLength(1));
      expect(trebleOnly.single.handScope, LearningHandScope.right);

      final bassOnly = StageLadderBuilder.build(<LearningStageVariantInput>[
        LearningStageVariantInput(
          variantId: 'v2',
          difficultyTier: 1,
          variantLabel: 'Bass Etude',
          score: _buildScore(
            key: const KeySignature(-1),
            treblePerSlice: 0,
            bassPerSlice: 1,
          ),
        ),
      ]);
      expect(
        bassOnly.map((s) => (s.keyMode, s.handScope)).toList(),
        const <(LearningKeyMode, LearningHandScope)>[
          (LearningKeyMode.naturalKey, LearningHandScope.left),
          (LearningKeyMode.original, LearningHandScope.left),
        ],
      );
    });

    test('omits unplayable LH phrase sections when first 4 bars have no bass notes', () {
      final stages = StageLadderBuilder.build(<LearningStageVariantInput>[
        LearningStageVariantInput(
          variantId: 'v1',
          difficultyTier: 1,
          variantLabel: 'Duet',
          score: _buildScore(
            key: KeySignature.cMajor,
            measureCount: 8,
            treblePerSlice: 1,
            bassPerSlice: 1,
            onlyTrebleInFirstHalf: true,
          ),
        ),
      ]);
      final lhStage = stages.firstWhere(
        (s) => s.handScope == LearningHandScope.left,
      );
      expect(lhStage.sections, hasLength(1));
      expect(lhStage.sections.single.label, 'Bars 5–8');
    });

    test('returns no stages for a zero-measure score', () {
      final emptyScore = Score(
        title: 'Empty',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        timeSignature: TimeSignature.common,
        measures: const <ScoreMeasure>[],
      );
      final stages = StageLadderBuilder.build(<LearningStageVariantInput>[
        LearningStageVariantInput(
          variantId: 'v1',
          difficultyTier: 1,
          variantLabel: 'Empty',
          score: emptyScore,
        ),
      ]);
      expect(stages, isEmpty);
    });
  });
}
