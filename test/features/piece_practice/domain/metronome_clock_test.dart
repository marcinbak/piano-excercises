import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/features/piece_practice/domain/metronome_clock.dart';
import 'package:piano_exercises/shared/music/music.dart';

Score _scoreWithMeters() {
  final quarter = DurationValue(base: NoteBaseDuration.quarter);
  final eighth = DurationValue(base: NoteBaseDuration.eighth);
  return ScoreTimelineReducer.reduce(
    title: 'Meter Study',
    initialTempo: TempoMark(100),
    initialTimeSignature: TimeSignature(4, 4),
    measures: <MeasureTimelineInput>[
      MeasureTimelineInput(
        measureNumber: 1,
        notes: <NoteTimelineInput>[
          for (var i = 0; i < 4; i += 1)
            NoteTimelineInput(
              clef: Clef.treble,
              diatonicNote: DiatonicNote.c,
              octave: 4,
              beatOffset: RationalBeats(i),
              duration: quarter,
            ),
        ],
        rests: const <RestTimelineInput>[],
      ),
      MeasureTimelineInput(
        measureNumber: 2,
        timeSignature: TimeSignature(3, 4),
        tempoMark: TempoMark(120),
        notes: <NoteTimelineInput>[
          for (var i = 0; i < 3; i += 1)
            NoteTimelineInput(
              clef: Clef.treble,
              diatonicNote: DiatonicNote.d,
              octave: 4,
              beatOffset: RationalBeats(i),
              duration: quarter,
            ),
        ],
        rests: const <RestTimelineInput>[],
      ),
      MeasureTimelineInput(
        measureNumber: 3,
        timeSignature: TimeSignature(6, 8),
        tempoMark: TempoMark(60),
        notes: <NoteTimelineInput>[
          for (var i = 0; i < 6; i += 1)
            NoteTimelineInput(
              clef: Clef.treble,
              diatonicNote: DiatonicNote.e,
              octave: 4,
              beatOffset: RationalBeats(i, 2),
              duration: eighth,
            ),
        ],
        rests: const <RestTimelineInput>[],
      ),
    ],
  );
}

int _peakAmplitude(Uint8List pcm16Le) {
  final data = ByteData.sublistView(pcm16Le);
  var peak = 0;
  for (var i = 0; i < data.lengthInBytes; i += 2) {
    final sample = data.getInt16(i, Endian.little).abs();
    if (sample > peak) {
      peak = sample;
    }
  }
  return peak;
}

void main() {
  group('MetronomeClock & MetronomeClickSynthesizer', () {
    test(
      'derives 1-measure count-in from 4/4 signature and accents beat 1',
      () {
        final score = _scoreWithMeters();
        final clock = MetronomeClock.forScore(
          score,
          loopRange: const MeasureLoopRange(
            startMeasureIndex: 0,
            endMeasureIndex: 0,
          ),
        );

        expect(clock.countInBeats, 4);
        expect(clock.effectiveBpm, 100);
        // 4 quarter beats at 100 BPM = 4 * 600ms = 2400ms.
        expect(clock.countInDurationMs, 2400);

        final countInBeats = clock.beats.where((b) => b.isCountIn).toList();
        expect(countInBeats, hasLength(4));
        expect(countInBeats[0].beatNumber, 1);
        expect(countInBeats[0].isAccented, isTrue);
        expect(countInBeats[0].scheduledMs, 0);
        expect(countInBeats[1].isAccented, isFalse);
        expect(countInBeats[1].scheduledMs, 600);
        expect(countInBeats[3].countInLabel, 'Count-in 4 / 4');

        expect(clock.activeCountInBeatAt(0)?.beatNumber, 1);
        expect(clock.activeCountInBeatAt(650)?.beatNumber, 2);
        expect(clock.activeCountInBeatAt(2400), isNull);

        expect(clock.pollUpTo(0).map((b) => b.beatNumber), [1]);
        expect(clock.pollUpTo(600).map((b) => b.beatNumber), [2]);
        expect(clock.pollUpTo(600), isEmpty);

        clock.reset();
        expect(clock.pollUpTo(0).map((b) => b.beatNumber), [1]);
      },
    );

    test(
      'inherits mid-score TimeSignature, TempoMark, and tempoScale on loop',
      () {
        final score = _scoreWithMeters();
        // Measure 2 (index 1) is 3/4 at 120 BPM; at 75% -> 90 BPM (~666.7ms/beat, 2000ms measure).
        final clock34 = MetronomeClock.forScore(
          score,
          loopRange: const MeasureLoopRange(
            startMeasureIndex: 1,
            endMeasureIndex: 1,
          ),
          tempoScale: 0.75,
        );
        expect(clock34.countInBeats, 3);
        expect(clock34.effectiveBpm, 90);
        expect(clock34.countInDurationMs, 2000);
        expect(
          clock34.activeCountInBeatAt(1340)?.countInLabel,
          'Count-in 3 / 3',
        );

        // Measure 3 (index 2) is 6/8 at 60 BPM (1000ms per quarter -> 500ms per eighth -> 3000ms count-in).
        final clock68 = MetronomeClock.forScore(
          score,
          loopRange: const MeasureLoopRange(
            startMeasureIndex: 2,
            endMeasureIndex: 2,
          ),
        );
        expect(clock68.countInBeats, 6);
        expect(clock68.countInDurationMs, 3000);
        expect(clock68.beats.where((b) => !b.isCountIn), hasLength(6));

        // Multi-meter scope (4/4 -> 3/4 -> 6/8) must derive count-in from starting measure (4/4).
        final multiClock = MetronomeClock.forScore(score);
        expect(multiClock.countInTimeSignature, TimeSignature(4, 4));
        expect(multiClock.countInBeats, 4);
      },
    );

    test('caps total beat schedule duration to maxScheduleDurationUs on huge durations', () {
      final hugeScore = Score(
        title: 'Huge',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        initialTempo: TempoMark(60),
        timeSignature: TimeSignature(4, 4),
        measures: <ScoreMeasure>[
          ScoreMeasure(
            measureNumber: 1,
            slices: <ScoreSlice>[
              ScoreSlice(
                sliceIndex: 0,
                measureNumber: 1,
                beatOffset: const RationalBeats.zero(),
                beatDuration: RationalBeats(10000),
              ),
            ],
          ),
        ],
      );
      final clock = MetronomeClock.forScore(hugeScore);
      expect(
        clock.totalDurationMs,
        lessThanOrEqualTo(MetronomeClock.maxScheduleDurationUs ~/ 1000),
      );
    });

    test(
      'synthesizes 24000 Hz 16-bit LE woodblock PCM with accented beat 1',
      () {
        const synth = MetronomeClickSynthesizer();
        expect(synth.sampleRate, 24000);
        expect(MetronomeClickSynthesizer.midiPercussionChannel, 9);

        final accented = synth.synthesizeClick(accented: true, durationMs: 35);
        final regular = synth.synthesizeClick(accented: false, durationMs: 35);

        expect(accented.lengthInBytes, (24000 * 35 ~/ 1000) * 2);
        expect(regular.lengthInBytes, accented.lengthInBytes);
        expect(_peakAmplitude(accented), greaterThan(_peakAmplitude(regular)));
        expect(_peakAmplitude(regular), greaterThan(1000));
      },
    );
  });
}
