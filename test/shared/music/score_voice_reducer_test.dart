import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/shared/music/music.dart';

ScoreNote _note(
  DiatonicNote note,
  int octave, {
  Clef clef = Clef.treble,
  Accidental accidental = Accidental.natural,
  TieType tie = TieType.none,
}) {
  return ScoreNote(
    staffNote: StaffNote.validated(
      note: note,
      octave: octave,
      clef: clef,
      accidental: accidental,
    ),
    duration: DurationValue(base: NoteBaseDuration.quarter),
    tie: tie,
  );
}

void main() {
  group('ScoreVoiceReducer', () {
    test('outline keeps highest treble note and lowest bass note', () {
      final score = Score(
        title: 'Chords',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        timeSignature: TimeSignature.common,
        measures: <ScoreMeasure>[
          ScoreMeasure(
            measureNumber: 1,
            slices: <ScoreSlice>[
              ScoreSlice(
                sliceIndex: 0,
                measureNumber: 1,
                beatOffset: const RationalBeats.zero(),
                beatDuration: RationalBeats(1, 1),
                trebleNotes: <ScoreNote>[
                  _note(DiatonicNote.c, 4),
                  _note(DiatonicNote.e, 4),
                  _note(DiatonicNote.g, 4),
                ],
                bassNotes: <ScoreNote>[
                  _note(DiatonicNote.c, 3, clef: Clef.bass),
                  _note(DiatonicNote.g, 3, clef: Clef.bass),
                ],
              ),
            ],
          ),
        ],
      );

      final outline = ScoreVoiceReducer.reduce(
        score,
        VoiceReductionMode.outline,
      );

      expect(
        outline.slices.single.trebleNotes.single.staffNote.note,
        DiatonicNote.g,
      );
      expect(
        outline.slices.single.bassNotes.single.staffNote.note,
        DiatonicNote.c,
      );
    });

    test('melodyOnly keeps highest treble note and removes bass notes', () {
      final score = Score(
        title: 'Melody',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        timeSignature: TimeSignature.common,
        measures: <ScoreMeasure>[
          ScoreMeasure(
            measureNumber: 1,
            slices: <ScoreSlice>[
              ScoreSlice(
                sliceIndex: 0,
                measureNumber: 1,
                beatOffset: const RationalBeats.zero(),
                beatDuration: RationalBeats(1, 1),
                trebleNotes: <ScoreNote>[
                  _note(DiatonicNote.e, 4),
                  _note(DiatonicNote.c, 5),
                ],
                bassNotes: <ScoreNote>[
                  _note(DiatonicNote.c, 3, clef: Clef.bass),
                ],
              ),
            ],
          ),
        ],
      );

      final melody = ScoreVoiceReducer.reduce(
        score,
        VoiceReductionMode.melodyOnly,
      );

      expect(melody.slices.single.trebleNotes.single.midiNote.number, 72);
      expect(melody.slices.single.bassNotes, isEmpty);
    });

    test(
      'sanitizes orphaned tie starts and stops when chord notes are dropped',
      () {
        final score = Score(
          title: 'Ties',
          scale: Scale.fromKeySignature(KeySignature.cMajor),
          timeSignature: TimeSignature.common,
          measures: <ScoreMeasure>[
            ScoreMeasure(
              measureNumber: 1,
              slices: <ScoreSlice>[
                // Slice 0 keeps G4(start), drops C4(start).
                ScoreSlice(
                  sliceIndex: 0,
                  measureNumber: 1,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.c, 4, tie: TieType.start),
                    _note(DiatonicNote.g, 4, tie: TieType.start),
                  ],
                ),
                // Slice 1 keeps A4(none), drops G4(stop) -> G4 in slice 0 loses stop.
                ScoreSlice(
                  sliceIndex: 1,
                  measureNumber: 1,
                  beatOffset: RationalBeats(1, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.stop),
                    _note(DiatonicNote.a, 4),
                  ],
                ),
                // Slice 2 keeps C4(stop) whose start was dropped in slice 0.
                ScoreSlice(
                  sliceIndex: 2,
                  measureNumber: 1,
                  beatOffset: RationalBeats(2, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.c, 4, tie: TieType.stop),
                  ],
                ),
              ],
            ),
          ],
        );

        final reduced = ScoreVoiceReducer.reduce(
          score,
          VoiceReductionMode.outline,
        );

        expect(reduced.slices[0].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[1].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[2].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[2].trebleNotes.single.requiresAttack, isTrue);
      },
    );
  });
}
