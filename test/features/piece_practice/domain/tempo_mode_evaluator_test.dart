import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/features/piece_practice/domain/tempo_mode_evaluator.dart';
import 'package:piano_exercises/features/piece_practice/domain/timing_tolerance.dart';
import 'package:piano_exercises/shared/music/music.dart';

Score _fourQuarterMeasureScore() {
  final quarter = DurationValue(base: NoteBaseDuration.quarter);
  return ScoreTimelineReducer.reduce(
    title: 'Four Quarters',
    initialTempo: TempoMark(120), // 500ms/beat -> countIn = 2000ms
    measures: <MeasureTimelineInput>[
      MeasureTimelineInput(
        measureNumber: 1,
        notes: <NoteTimelineInput>[
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.c,
            octave: 4,
            beatOffset: const RationalBeats.zero(),
            duration: quarter,
          ),
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.d,
            octave: 4,
            beatOffset: RationalBeats(1),
            duration: quarter,
          ),
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.e,
            octave: 4,
            beatOffset: RationalBeats(2),
            duration: quarter,
          ),
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.f,
            octave: 4,
            beatOffset: RationalBeats(3),
            duration: quarter,
          ),
        ],
        rests: const <RestTimelineInput>[],
      ),
    ],
  );
}

Score _twoMeasurePolyphonicScore() {
  final half = DurationValue(base: NoteBaseDuration.half);
  return ScoreTimelineReducer.reduce(
    title: 'Poly Two',
    initialTempo: TempoMark(120), // 500ms/beat -> 2000ms/measure
    measures: <MeasureTimelineInput>[
      MeasureTimelineInput(
        measureNumber: 1,
        notes: <NoteTimelineInput>[
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.c,
            octave: 4,
            beatOffset: const RationalBeats.zero(),
            duration: half,
            tie: TieType.start,
          ),
          NoteTimelineInput(
            clef: Clef.bass,
            diatonicNote: DiatonicNote.c,
            octave: 3,
            beatOffset: const RationalBeats.zero(),
            duration: half,
          ),
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.c,
            octave: 4,
            beatOffset: RationalBeats(2),
            duration: half,
            tie: TieType.stop,
          ),
          NoteTimelineInput(
            clef: Clef.bass,
            diatonicNote: DiatonicNote.g,
            octave: 3,
            beatOffset: RationalBeats(2),
            duration: half,
          ),
        ],
        rests: const <RestTimelineInput>[],
      ),
      MeasureTimelineInput(
        measureNumber: 2,
        notes: <NoteTimelineInput>[
          NoteTimelineInput(
            clef: Clef.treble,
            diatonicNote: DiatonicNote.e,
            octave: 4,
            beatOffset: const RationalBeats.zero(),
            duration: half,
          ),
        ],
        rests: <RestTimelineInput>[
          RestTimelineInput(
            clef: Clef.bass,
            beatOffset: const RationalBeats.zero(),
            duration: DurationValue(base: NoteBaseDuration.whole),
          ),
        ],
      ),
    ],
  );
}

void main() {
  group('TempoModeEvaluator', () {
    test('grades onTime, offBeat, missed, and wrong-pitch onsets with rolling playhead', () {
      final score = _fourQuarterMeasureScore();
      final eval = TempoModeEvaluator.forScore(
        score: score,
        handMode: HandMode.right,
        tolerance: TimingTolerance.standard, // ±110 / ±200
      );

      // Count-in is 2000ms; targets at 2000, 2500, 3000, 3500; run ends at 4000ms.
      expect(eval.countInDurationMs, 2000);
      expect(eval.targets, hasLength(4));
      expect(eval.playheadAt(500)?.sliceIndex, 0);

      // Early warm-up hit during count-in (1200ms) is ignored safely.
      final warmup = eval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(61)},
        flushElapsedMs: 1200,
      );
      expect(warmup.events, isEmpty);

      // Beat 1: C4 (60) at 2040ms (+40ms) -> onTime.
      final h1 = eval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(60)},
        flushElapsedMs: 2040,
      );
      expect(h1.events.single.grade, TimingHitGrade.onTime);
      expect(h1.events.single.timingOffsetMs, 40);

      // Beat 2: D4 (62) at 2660ms (+160ms) -> offBeat.
      final h2 = eval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(62)},
        flushElapsedMs: 2660,
      );
      expect(h2.events.single.grade, TimingHitGrade.offBeat);
      expect(h2.events.single.timingOffsetMs, 160);
      expect(eval.playheadAt(3050)?.sliceIndex, 2);

      // Beat 3: wrong note F#4 (66) at 3010ms -> missed with WrongNoteOverlay.
      final h3 = eval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(66)},
        flushElapsedMs: 3010,
      );
      expect(h3.events.single.grade, TimingHitGrade.missed);
      expect(h3.wrongSliceIndex, 2);
      expect(h3.wrongStaffNotes, isNotEmpty);

      // Advance past Beat 4 (3500 + 200 = 3700) to bar end 4000ms -> Beat 4 expires missed & completes.
      final tail = eval.advanceTo(4000);
      expect(tail.single.sliceIndex, 3);
      expect(tail.single.grade, TimingHitGrade.missed);
      expect(eval.isCompleted, isTrue);

      final summary = eval.buildSummary();
      expect(summary.totalTargets, 4);
      expect(summary.onTimeCount, 1);
      expect(summary.offBeatCount, 1);
      expect(summary.missedCount, 2);
      expect(summary.wrongNotesCount, 1);
      expect(summary.hitGradesBySliceIndex, const <int, TimingHitGrade>{
        0: TimingHitGrade.onTime,
        1: TimingHitGrade.offBeat,
        2: TimingHitGrade.missed,
        3: TimingHitGrade.missed,
      });
      expect(summary.mistakes, hasLength(3)); // 1 offBeat + 1 wrong + 1 expired
      expect(summary.mistakes.first.timingOffsetMs, 160);
      expect(summary.mistakes.last.timingOffsetMs, isNull);
    });

    test(
      'local +-1 slice resync prevents cascade after a single missed note',
      () {
        final quarter = DurationValue(base: NoteBaseDuration.quarter);
        final fastScore = ScoreTimelineReducer.reduce(
          title: 'Fast Repeated',
          initialTempo: TempoMark(240), // 250ms per beat -> countIn = 1000ms
          measures: <MeasureTimelineInput>[
            MeasureTimelineInput(
              measureNumber: 1,
              notes: <NoteTimelineInput>[
                NoteTimelineInput(
                  clef: Clef.treble,
                  diatonicNote: DiatonicNote.c,
                  octave: 4,
                  beatOffset: const RationalBeats.zero(),
                  duration: quarter,
                ),
                NoteTimelineInput(
                  clef: Clef.treble,
                  diatonicNote: DiatonicNote.d,
                  octave: 4,
                  beatOffset: RationalBeats(1),
                  duration: quarter,
                ),
                NoteTimelineInput(
                  clef: Clef.treble,
                  diatonicNote: DiatonicNote.e,
                  octave: 4,
                  beatOffset: RationalBeats(2),
                  duration: quarter,
                ),
                NoteTimelineInput(
                  clef: Clef.treble,
                  diatonicNote: DiatonicNote.f,
                  octave: 4,
                  beatOffset: RationalBeats(3),
                  duration: quarter,
                ),
              ],
              rests: const <RestTimelineInput>[],
            ),
          ],
        );
        final eval = TempoModeEvaluator.forScore(
          score: fastScore,
          handMode: HandMode.right,
          tolerance: TimingTolerance
              .relaxed, // ±180 / ±320 overlaps adjacent 250ms beats
        );
        // Targets at: 1000 (C4), 1250 (D4), 1500 (E4), 1750 (F4).

        // Hit slice 0 (C4) on time.
        expect(
          eval
              .onChordFlush(
                playedPitches: <MidiNote>{MidiNote.fromNumber(60)},
                flushElapsedMs: 1005,
              )
              .events
              .single
              .grade,
          TimingHitGrade.onTime,
        );

        // Skip slice 1 (D4 @ 1250) completely, and play slice 2 (E4 @ 1500) at 1490ms!
        // Even though 1490ms is still inside D4's relaxed ±320ms window, +1 resync matches E4!
        final resynced = eval.onChordFlush(
          playedPitches: <MidiNote>{MidiNote.fromNumber(64)},
          flushElapsedMs: 1490,
        );
        expect(resynced.events, hasLength(2));
        expect(resynced.events[0].sliceIndex, 1);
        expect(resynced.events[0].grade, TimingHitGrade.missed);
        expect(resynced.events[1].sliceIndex, 2);
        expect(resynced.events[1].grade, TimingHitGrade.onTime);

        // Slice 3 (F4 @ 1750) remains perfectly aligned.
        final fHit = eval.onChordFlush(
          playedPitches: <MidiNote>{MidiNote.fromNumber(65)},
          flushElapsedMs: 1755,
        );
        expect(fHit.events.single.sliceIndex, 3);
        expect(fHit.events.single.grade, TimingHitGrade.onTime);
      },
    );

    test('absorbs late -1 tail hit and supports polyphonic chords, ties, and loopRange', () {
      final poly = _twoMeasurePolyphonicScore();
      // Measure 1 only via loopRange: targets at 2000ms (C4+C3) and 3000ms (G3 with tied C4).
      final eval = TempoModeEvaluator.forScore(
        score: poly,
        handMode: HandMode.both,
        tolerance: TimingTolerance.standard,
        loopRange: const MeasureLoopRange(
          startMeasureIndex: 0,
          endMeasureIndex: 0,
        ),
      );
      expect(eval.targets, hasLength(2));

      // Staggered polyphonic chord: C4 at 1980ms then C3 at 2030ms -> graded onTime at 1980ms (-20ms).
      final p1 = eval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(60)},
        flushElapsedMs: 1980,
      );
      expect(p1.events, isEmpty);
      final p2 = eval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(48)},
        flushElapsedMs: 2030,
      );
      expect(p2.events.single.grade, TimingHitGrade.onTime);
      expect(p2.events.single.timingOffsetMs, -20);

      // Slice 1 expects G3 (55) and allows tied C4 (60).
      final g3 = eval.onChordFlush(
        playedPitches: <MidiNote>{
          MidiNote.fromNumber(55),
          MidiNote.fromNumber(60),
        },
        flushElapsedMs: 3000,
      );
      expect(g3.events.single.grade, TimingHitGrade.onTime);
      eval.advanceTo(4000);
      expect(eval.isCompleted, isTrue);

      // Test -1 late tail absorption on 4-quarter score (Standard ±200ms).
      final four = _fourQuarterMeasureScore();
      final tailEval = TempoModeEvaluator.forScore(
        score: four,
        handMode: HandMode.right,
        tolerance: TimingTolerance.standard,
      );
      // Slice 0 (C4 @ 2000) expires at 2201 -> cursor advances to Slice 1 (D4 @ 2500).
      tailEval.advanceTo(2220);
      // Late C4 (60) arrives at 2250ms (+250ms past Slice 0, before Slice 1's window at 2300ms):
      // backward -1 resync ignores it without poisoning Slice 1!
      final lateTail = tailEval.onChordFlush(
        playedPitches: <MidiNote>{MidiNote.fromNumber(60)},
        flushElapsedMs: 2250,
      );
      expect(lateTail.events, isEmpty);
      expect(
        tailEval
            .onChordFlush(
              playedPitches: <MidiNote>{MidiNote.fromNumber(62)},
              flushElapsedMs: 2500,
            )
            .events
            .single
            .grade,
        TimingHitGrade.onTime,
      );
    });
  });
}
