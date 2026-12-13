import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplifier.dart';
import 'package:piano_exercises/shared/music/music.dart';

void main() {
  group('ScoreSimplifier', () {
    Score buildDMajorChordalScore() {
      final dMajor = Scale.fromKeySignature(const KeySignature(2));
      return Score(
        title: 'Ode to Joy',
        artist: 'Beethoven',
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
                beatDuration: RationalBeats(2, 1),
                trebleNotes: <ScoreNote>[
                  ScoreNote(
                    staffNote: StaffNote.validated(
                      note: DiatonicNote.d,
                      octave: 4,
                      clef: Clef.treble,
                    ),
                    duration: DurationValue(base: NoteBaseDuration.half),
                  ),
                  ScoreNote(
                    staffNote: StaffNote.validated(
                      note: DiatonicNote.f,
                      octave: 4,
                      clef: Clef.treble,
                      accidental: Accidental.sharp,
                    ),
                    duration: DurationValue(base: NoteBaseDuration.half),
                  ),
                ],
                bassNotes: <ScoreNote>[
                  ScoreNote(
                    staffNote: StaffNote.validated(
                      note: DiatonicNote.d,
                      octave: 3,
                      clef: Clef.bass,
                    ),
                    duration: DurationValue(base: NoteBaseDuration.half),
                  ),
                  ScoreNote(
                    staffNote: StaffNote.validated(
                      note: DiatonicNote.a,
                      octave: 3,
                      clef: Clef.bass,
                    ),
                    duration: DurationValue(base: NoteBaseDuration.half),
                  ),
                ],
              ),
              ScoreSlice(
                sliceIndex: 1,
                measureNumber: 1,
                beatOffset: RationalBeats(2, 1),
                beatDuration: RationalBeats(2, 1),
                trebleNotes: <ScoreNote>[
                  ScoreNote(
                    staffNote: StaffNote.validated(
                      note: DiatonicNote.g,
                      octave: 4,
                      clef: Clef.treble,
                    ),
                    duration: DurationValue(base: NoteBaseDuration.half),
                  ),
                ],
                bassNotes: <ScoreNote>[
                  ScoreNote(
                    staffNote: StaffNote.validated(
                      note: DiatonicNote.a,
                      octave: 2,
                      clef: Clef.bass,
                    ),
                    duration: DurationValue(base: NoteBaseDuration.half),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    }

    test('returns identical instance when options do not modify score', () {
      final score = buildDMajorChordalScore();
      expect(
        identical(
          ScoreSimplifier.apply(score, ScoreSimplificationOptions.original),
          score,
        ),
        isTrue,
      );
    });

    test(
      'composes transposition and voice reduction and round-trips MusicXML',
      () {
        final source = buildDMajorChordalScore();
        const options = ScoreSimplificationOptions(
          keyMode: KeySimplificationMode.naturalKey,
          voiceMode: VoiceReductionMode.outline,
        );

        final simplified = ScoreSimplifier.apply(source, options);
        expect(simplified.scale.keySignature, KeySignature.cMajor);
        expect(
          simplified.slices[0].trebleNotes.single.midiNote.number,
          64,
        ); // E4
        expect(simplified.slices[0].bassNotes.single.midiNote.number, 48); // C3
        expect(
          simplified.slices[1].trebleNotes.single.midiNote.number,
          65,
        ); // F4
        expect(simplified.slices[1].bassNotes.single.midiNote.number, 43); // G2

        const serializer = MusicXmlScoreSerializer();
        const parser = MusicXmlScoreParser();
        final bytes = serializer.serialize(simplified);
        final reparsed = parser.parseBytes(
          bytes,
          fileName: 'simplified.musicxml',
        );

        expect(reparsed.score.scale.keySignature, KeySignature.cMajor);
        expect(
          reparsed.score.slices.first.trebleNotes.single.midiNote.number,
          64,
        );
        expect(
          reparsed.score.slices.first.bassNotes.single.midiNote.number,
          48,
        );
      },
    );
  });
}
