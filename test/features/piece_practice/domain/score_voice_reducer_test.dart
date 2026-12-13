import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_voice_reducer.dart';
import 'package:piano_exercises/shared/music/music.dart';

ScoreNote _note(
  DiatonicNote note,
  int octave, {
  Clef clef = Clef.treble,
  Accidental accidental = Accidental.natural,
  TieType tie = TieType.none,
  DurationValue? duration,
  int voice = 1,
}) {
  return ScoreNote(
    staffNote: StaffNote.validated(
      note: note,
      octave: octave,
      clef: clef,
      accidental: accidental,
    ),
    duration: duration ?? DurationValue(base: NoteBaseDuration.quarter),
    tie: tie,
    voice: voice,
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

    test(
      'dropped middle continueTie never bridges start and stop across slices',
      () {
        final score = Score(
          title: 'Dropped ContinueTie',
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
                    _note(DiatonicNote.g, 4, tie: TieType.start),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 1,
                  measureNumber: 1,
                  beatOffset: RationalBeats(1, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.continueTie),
                    _note(DiatonicNote.b, 4),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 2,
                  measureNumber: 1,
                  beatOffset: RationalBeats(2, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.stop),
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
        expect(
          reduced.slices[1].trebleNotes.single.staffNote.note,
          DiatonicNote.b,
        );
        expect(reduced.slices[2].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[2].trebleNotes.single.requiresAttack, isTrue);
      },
    );

    test(
      'dropped adjacent stop and start never bridge unrelated tie segments',
      () {
        final score = Score(
          title: 'Two Ties Bridged',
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
                    _note(DiatonicNote.g, 4, tie: TieType.start),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 1,
                  measureNumber: 1,
                  beatOffset: RationalBeats(1, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.stop),
                    _note(DiatonicNote.b, 4),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 2,
                  measureNumber: 1,
                  beatOffset: RationalBeats(2, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.start),
                    _note(DiatonicNote.c, 5),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 3,
                  measureNumber: 1,
                  beatOffset: RationalBeats(3, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.stop),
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
        expect(
          reduced.slices[1].trebleNotes.single.staffNote.note,
          DiatonicNote.b,
        );
        expect(
          reduced.slices[2].trebleNotes.single.staffNote.note,
          DiatonicNote.c,
        );
        expect(reduced.slices[3].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[3].trebleNotes.single.requiresAttack, isTrue);
      },
    );

    test(
      'surviving TieType.none and expired tie-end never bridge across slices',
      () {
        final score = Score(
          title: 'TieType.none & Expired',
          scale: Scale.fromKeySignature(KeySignature.cMajor),
          timeSignature: TimeSignature.common,
          measures: <ScoreMeasure>[
            ScoreMeasure(
              measureNumber: 1,
              slices: <ScoreSlice>[
                // TieType.none in slice 1 invalidates slice 0 -> slice 2 on G4.
                ScoreSlice(
                  sliceIndex: 0,
                  measureNumber: 1,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.start),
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
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.g, 4, tie: TieType.stop),
                  ],
                ),
              ],
            ),
            ScoreMeasure(
              measureNumber: 2,
              slices: <ScoreSlice>[
                // Quarter C4(start) expires at slice 1 (B4) and never bridges to slice 2 C4(stop).
                ScoreSlice(
                  sliceIndex: 3,
                  measureNumber: 2,
                  beatOffset: const RationalBeats.zero(),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[
                    _note(DiatonicNote.c, 4, tie: TieType.start),
                  ],
                ),
                ScoreSlice(
                  sliceIndex: 4,
                  measureNumber: 2,
                  beatOffset: RationalBeats(1, 1),
                  beatDuration: RationalBeats(1, 1),
                  trebleNotes: <ScoreNote>[_note(DiatonicNote.b, 4)],
                ),
                ScoreSlice(
                  sliceIndex: 5,
                  measureNumber: 2,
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
        expect(reduced.slices[3].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[5].trebleNotes.single.tie, TieType.none);
        expect(reduced.slices[5].trebleNotes.single.requiresAttack, isTrue);
      },
    );

    test('sanitizes dropped bass continueTie endpoints in outline mode', () {
      final score = Score(
        title: 'Bass Ties',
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
                bassNotes: <ScoreNote>[
                  _note(DiatonicNote.c, 3, clef: Clef.bass, tie: TieType.start),
                ],
              ),
              ScoreSlice(
                sliceIndex: 1,
                measureNumber: 1,
                beatOffset: RationalBeats(1, 1),
                beatDuration: RationalBeats(1, 1),
                bassNotes: <ScoreNote>[
                  _note(DiatonicNote.a, 2, clef: Clef.bass),
                  _note(
                    DiatonicNote.c,
                    3,
                    clef: Clef.bass,
                    tie: TieType.continueTie,
                  ),
                ],
              ),
              ScoreSlice(
                sliceIndex: 2,
                measureNumber: 1,
                beatOffset: RationalBeats(2, 1),
                beatDuration: RationalBeats(1, 1),
                bassNotes: <ScoreNote>[
                  _note(DiatonicNote.c, 3, clef: Clef.bass, tie: TieType.stop),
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

      expect(reduced.slices[0].bassNotes.single.tie, TieType.none);
      expect(reduced.slices[1].bassNotes.single.staffNote.note, DiatonicNote.a);
      expect(reduced.slices[2].bassNotes.single.tie, TieType.none);
      expect(reduced.slices[2].bassNotes.single.requiresAttack, isTrue);
    });

    test('preserves valid polyphonic tie spanning over an intervening non-matching slice', () {
      final half = DurationValue(base: NoteBaseDuration.half);
      final score = Score(
        title: 'Valid Span',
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
                  _note(DiatonicNote.g, 4, tie: TieType.start, duration: half),
                ],
              ),
              ScoreSlice(
                sliceIndex: 1,
                measureNumber: 1,
                beatOffset: RationalBeats(1, 1),
                beatDuration: RationalBeats(1, 1),
                trebleNotes: <ScoreNote>[_note(DiatonicNote.f, 4)],
              ),
              ScoreSlice(
                sliceIndex: 2,
                measureNumber: 1,
                beatOffset: RationalBeats(2, 1),
                beatDuration: RationalBeats(1, 1),
                trebleNotes: <ScoreNote>[
                  _note(DiatonicNote.g, 4, tie: TieType.stop),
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

      expect(reduced.slices[0].trebleNotes.single.tie, TieType.start);
      expect(
        reduced.slices[1].trebleNotes.single.staffNote.note,
        DiatonicNote.f,
      );
      expect(reduced.slices[2].trebleNotes.single.tie, TieType.stop);
      expect(reduced.slices[2].trebleNotes.single.requiresAttack, isFalse);
    });

    test('different-duration ties on same pitch do not falsely match early and leave orphaned stop', () {
      final half = DurationValue(base: NoteBaseDuration.half);
      final score = Score(
        title: 'Mixed Duration Unison Ties',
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
                  _note(
                    DiatonicNote.g,
                    4,
                    tie: TieType.start,
                    duration: half,
                    voice: 1,
                  ),
                  _note(DiatonicNote.g, 4, tie: TieType.start, voice: 2),
                ],
              ),
              ScoreSlice(
                sliceIndex: 1,
                measureNumber: 1,
                beatOffset: RationalBeats(1, 1),
                beatDuration: RationalBeats(1, 1),
                trebleNotes: <ScoreNote>[
                  _note(DiatonicNote.g, 4, tie: TieType.stop, voice: 2),
                ],
              ),
              ScoreSlice(
                sliceIndex: 2,
                measureNumber: 1,
                beatOffset: RationalBeats(2, 1),
                beatDuration: RationalBeats(1, 1),
                trebleNotes: <ScoreNote>[
                  _note(DiatonicNote.g, 4, tie: TieType.stop, voice: 1),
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

      for (final slice in reduced.slices) {
        final note = slice.trebleNotes.single;
        expect(note.tie, isNot(TieType.stop));
        expect(note.tie, TieType.none);
        expect(note.requiresAttack, isTrue);
      }
    });

    test('melodyOnly clears bassRest while keeping trebleRest', () {
      final score = Score(
        title: 'Rests',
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
                trebleNotes: <ScoreNote>[_note(DiatonicNote.g, 4)],
                bassRest: RestEvent(
                  clef: Clef.bass,
                  duration: DurationValue(base: NoteBaseDuration.quarter),
                ),
              ),
              ScoreSlice(
                sliceIndex: 1,
                measureNumber: 1,
                beatOffset: RationalBeats(1, 1),
                beatDuration: RationalBeats(1, 1),
                trebleRest: RestEvent(
                  clef: Clef.treble,
                  duration: DurationValue(base: NoteBaseDuration.quarter),
                ),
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
      final outline = ScoreVoiceReducer.reduce(
        score,
        VoiceReductionMode.outline,
      );

      expect(melody.slices[0].bassRest, isNull);
      expect(melody.slices[1].trebleRest, isNotNull);
      expect(melody.slices[1].bassNotes, isEmpty);
      expect(melody.slices[1].bassRest, isNull);
      expect(outline.slices[0].bassRest, isNotNull);
    });
  });
}
