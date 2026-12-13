import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_transposer.dart';
import 'package:piano_exercises/shared/music/music.dart';

ScoreNote _note(
  DiatonicNote note,
  int octave, {
  Clef clef = Clef.treble,
  Accidental accidental = Accidental.natural,
  TieType tie = TieType.none,
  bool showAccidental = false,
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
    showAccidental: showAccidental,
  );
}

Score _singleMeasureScore({
  required Scale scale,
  required List<ScoreSlice> slices,
  KeySignature? measureKey,
}) {
  return Score(
    title: 'Test',
    scale: scale,
    timeSignature: TimeSignature.common,
    measures: <ScoreMeasure>[
      ScoreMeasure(
        measureNumber: 1,
        slices: slices,
        keySignature: measureKey ?? scale.keySignature,
      ),
    ],
  );
}

void main() {
  group('ScoreTransposer', () {
    test('semitoneShiftToNaturalKey maps all 15 key signatures to C/Am', () {
      for (var fifths = -7; fifths <= 7; fifths += 1) {
        final key = KeySignature(fifths);
        final shift = ScoreTransposer.semitoneShiftToNaturalKey(key);
        expect(shift, inInclusiveRange(-6, 5));

        final majorScale = Scale.fromKeySignature(key, mode: ScaleMode.major);
        final majorTonicPc =
            (majorScale.tonic.semitoneOffset +
                majorScale.tonicAccidental.semitoneDelta) %
            12;
        expect((majorTonicPc + shift) % 12, 0, reason: 'fifths=$fifths major');

        final minorScale = Scale.fromKeySignature(key, mode: ScaleMode.minor);
        final minorTonicPc =
            (minorScale.tonic.semitoneOffset +
                minorScale.tonicAccidental.semitoneDelta) %
            12;
        expect((minorTonicPc + shift) % 12, 9, reason: 'fifths=$fifths minor');
      }
    });

    test('transposes D major Ode to Joy motif to C major on white keys', () {
      final dMajor = Scale.fromKeySignature(const KeySignature(2));
      final score = _singleMeasureScore(
        scale: dMajor,
        slices: <ScoreSlice>[
          ScoreSlice(
            sliceIndex: 0,
            measureNumber: 1,
            beatOffset: const RationalBeats.zero(),
            beatDuration: RationalBeats(1, 1),
            trebleNotes: <ScoreNote>[
              _note(DiatonicNote.f, 4, accidental: Accidental.sharp),
            ],
          ),
          ScoreSlice(
            sliceIndex: 1,
            measureNumber: 1,
            beatOffset: RationalBeats(1, 1),
            beatDuration: RationalBeats(1, 1),
            trebleNotes: <ScoreNote>[_note(DiatonicNote.g, 4)],
          ),
          ScoreSlice(
            sliceIndex: 2,
            measureNumber: 1,
            beatOffset: RationalBeats(2, 1),
            beatDuration: RationalBeats(1, 1),
            trebleNotes: <ScoreNote>[_note(DiatonicNote.a, 4)],
          ),
        ],
      );

      final transposed = ScoreTransposer.transposeToNaturalKey(score);

      expect(transposed.scale.keySignature, KeySignature.cMajor);
      expect(transposed.scale.mode, ScaleMode.major);
      expect(transposed.measures.first.keySignature, KeySignature.cMajor);
      expect(
        transposed.slices.map((s) => s.trebleNotes.single.staffNote).toList(),
        <StaffNote>[
          StaffNote.validated(
            note: DiatonicNote.e,
            octave: 4,
            clef: Clef.treble,
          ),
          StaffNote.validated(
            note: DiatonicNote.f,
            octave: 4,
            clef: Clef.treble,
          ),
          StaffNote.validated(
            note: DiatonicNote.g,
            octave: 4,
            clef: Clef.treble,
          ),
        ],
      );
      expect(
        transposed.slices.every((s) => !s.trebleNotes.single.showAccidental),
        isTrue,
      );
    });

    test('transposes minor key to A minor while preserving mode', () {
      final eMinor = Scale.fromKeySignature(
        const KeySignature(1),
        mode: ScaleMode.minor,
      );
      final score = _singleMeasureScore(
        scale: eMinor,
        slices: <ScoreSlice>[
          ScoreSlice(
            sliceIndex: 0,
            measureNumber: 1,
            beatOffset: const RationalBeats.zero(),
            beatDuration: RationalBeats(1, 1),
            trebleNotes: <ScoreNote>[
              _note(DiatonicNote.e, 4),
              _note(DiatonicNote.f, 4, accidental: Accidental.sharp),
            ],
          ),
        ],
      );

      final transposed = ScoreTransposer.transposeToNaturalKey(score);

      expect(transposed.scale.keySignature, KeySignature.cMajor);
      expect(transposed.scale.mode, ScaleMode.minor);
      expect(transposed.scale.label, 'A Minor');
      expect(
        transposed.slices.single.trebleNotes.map((n) => n.staffNote).toList(),
        <StaffNote>[
          StaffNote.validated(
            note: DiatonicNote.a,
            octave: 4,
            clef: Clef.treble,
          ),
          StaffNote.validated(
            note: DiatonicNote.b,
            octave: 4,
            clef: Clef.treble,
          ),
        ],
      );
    });

    test(
      'preserves relative modulation on mid-piece key signature changes',
      () {
        final dMajor = Scale.fromKeySignature(const KeySignature(2));
        final score = Score(
          title: 'Modulating',
          scale: dMajor,
          timeSignature: TimeSignature.common,
          measures: <ScoreMeasure>[
            ScoreMeasure(
              measureNumber: 1,
              keySignature: const KeySignature(2),
              slices: <ScoreSlice>[
                ScoreSlice(
                  sliceIndex: 0,
                  measureNumber: 1,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[_note(DiatonicNote.d, 4)],
                ),
              ],
            ),
            ScoreMeasure(
              measureNumber: 2,
              // Modulates up a fifth: D major (+2) -> A major (+3).
              keySignature: const KeySignature(3),
              slices: <ScoreSlice>[
                ScoreSlice(
                  sliceIndex: 1,
                  measureNumber: 2,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, accidental: Accidental.sharp),
                  ],
                ),
              ],
            ),
          ],
        );

        final transposed = ScoreTransposer.transposeToNaturalKey(score);

        expect(transposed.measures[0].keySignature, const KeySignature(0));
        // Transposed modulation: C major (0) -> G major (+1).
        expect(transposed.measures[1].keySignature, const KeySignature(1));
        final m2Note = transposed.measures[1].slices.single.trebleNotes.single;
        // G#4 - 2 semitones = F#4, diatonic in G major -> no inline accidental.
        expect(m2Note.staffNote.note, DiatonicNote.f);
        expect(m2Note.staffNote.accidental, Accidental.sharp);
        expect(m2Note.showAccidental, isFalse);
      },
    );

    test(
      'does not let tied continuation pollute intra-measure accidentals',
      () {
        final dMajor = Scale.fromKeySignature(const KeySignature(2));
        final score = Score(
          title: 'Tie Check',
          scale: dMajor,
          timeSignature: TimeSignature.common,
          measures: <ScoreMeasure>[
            ScoreMeasure(
              measureNumber: 1,
              keySignature: const KeySignature(2),
              slices: <ScoreSlice>[
                ScoreSlice(
                  sliceIndex: 0,
                  measureNumber: 1,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    // G#4 in D major -> F#4 in C major (chromatic sharp).
                    _note(
                      DiatonicNote.g,
                      4,
                      accidental: Accidental.sharp,
                      tie: TieType.start,
                      showAccidental: true,
                    ),
                  ],
                ),
              ],
            ),
            ScoreMeasure(
              measureNumber: 2,
              slices: <ScoreSlice>[
                ScoreSlice(
                  sliceIndex: 1,
                  measureNumber: 2,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(
                      DiatonicNote.g,
                      4,
                      accidental: Accidental.sharp,
                      tie: TieType.stop,
                    ),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 2,
                  measureNumber: 2,
                  beatOffset: RationalBeats(1, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    // G4 in D major -> F4 natural in C major.
                    _note(DiatonicNote.g, 4),
                  ],
                ),
              ],
            ),
          ],
        );

        final transposed = ScoreTransposer.transposeToNaturalKey(score);
        final tiedStop = transposed.measures[1].slices[0].trebleNotes.single;
        final nextFNatural =
            transposed.measures[1].slices[1].trebleNotes.single;

        expect(tiedStop.showAccidental, isFalse);
        expect(nextFNatural.staffNote.note, DiatonicNote.f);
        expect(nextFNatural.staffNote.accidental, Accidental.natural);
        expect(nextFNatural.showAccidental, isFalse);
      },
    );

    test('returns identical score when already in natural key', () {
      final score = _singleMeasureScore(
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        slices: <ScoreSlice>[
          ScoreSlice(
            sliceIndex: 0,
            measureNumber: 1,
            beatOffset: const RationalBeats.zero(),
            beatDuration: RationalBeats(1, 1),
            trebleNotes: <ScoreNote>[_note(DiatonicNote.c, 4)],
          ),
        ],
      );

      expect(
        identical(ScoreTransposer.transposeToNaturalKey(score), score),
        isTrue,
      );
    });
  });
}
