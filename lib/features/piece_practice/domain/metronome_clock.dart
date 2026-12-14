import 'dart:math' as math;
import 'dart:typed_data';

import 'package:piano_exercises/features/piece_practice/domain/measure_loop_range.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Pure-Dart woodblock click PCM synthesizer (`16-bit LE` mono at `24000 Hz`) and GM ch.10 mapping.
final class MetronomeClickSynthesizer {
  const MetronomeClickSynthesizer({this.sampleRate = defaultSampleRate});

  static const int defaultSampleRate = 24000;
  static const int defaultDurationMs = 35;

  /// Zero-based MIDI channel `9` corresponds to General MIDI Channel 10 percussion.
  static const int midiPercussionChannel = 9;
  static const int accentedMidiPercussionNote = 76; // Hi Wood Block
  static const int regularMidiPercussionNote = 77; // Low Wood Block

  static final Map<(int, bool, int), Uint8List> _cache =
      <(int, bool, int), Uint8List>{};

  final int sampleRate;

  /// Synthesizes or retrieves cached `16-bit LE` mono woodblock PCM bytes.
  Uint8List synthesizeClick({
    required bool accented,
    int durationMs = defaultDurationMs,
  }) {
    final key = (sampleRate, accented, durationMs);
    return _cache.putIfAbsent(key, () => _buildClick(accented, durationMs));
  }

  Uint8List _buildClick(bool accented, int durationMs) {
    final sampleCount = math.max(1, (sampleRate * durationMs) ~/ 1000);
    final pcm = Uint8List(sampleCount * 2);
    final data = ByteData.sublistView(pcm);
    final f1 = accented ? 1180.0 : 820.0;
    final f2 = accented ? 1840.0 : 1290.0;
    final amp = accented ? 0.85 : 0.56;
    final decay = accented ? 115.0 : 135.0;
    final attackSamples = math.max(1, (sampleRate * 0.0012).round());

    for (var i = 0; i < sampleCount; i += 1) {
      final t = i / sampleRate;
      final attack = i < attackSamples
          ? 0.5 * (1.0 - math.cos(math.pi * i / attackSamples))
          : 1.0;
      final env = attack * math.exp(-decay * t);
      final wave =
          0.72 * math.sin(2.0 * math.pi * f1 * t) +
          0.28 * math.sin(2.0 * math.pi * f2 * t);
      final pcm16 = (amp * env * wave * 32000.0).round().clamp(-32767, 32767);
      data.setInt16(i * 2, pcm16, Endian.little);
    }
    return pcm;
  }
}

/// Scheduled metronome beat emitted during count-in or performance.
final class MetronomeBeatEvent {
  const MetronomeBeatEvent({
    required this.beatNumber,
    required this.beatsPerMeasure,
    required this.isAccented,
    required this.isCountIn,
    required this.measureNumber,
    required this.scheduledMs,
  });

  final int beatNumber;
  final int beatsPerMeasure;
  final bool isAccented;
  final bool isCountIn;
  final int measureNumber;
  final int scheduledMs;

  String get countInLabel => 'Count-in $beatNumber / $beatsPerMeasure';
}

/// Pure-Dart metronome beat scheduler with 1-measure time-signature count-in.
final class MetronomeClock {
  MetronomeClock._({
    required this.countInTimeSignature,
    required this.effectiveBpm,
    required this.countInDurationMs,
    required this.totalDurationMs,
    required List<MetronomeBeatEvent> beats,
  }) : beats = List<MetronomeBeatEvent>.unmodifiable(beats);

  /// Builds a beat schedule spanning a 1-measure count-in and [score] measures in scope.
  factory MetronomeClock.forScore(
    Score score, {
    MeasureLoopRange? loopRange,
    double tempoScale = 1.0,
    int defaultBpm = 100,
  }) {
    final safeScale = (tempoScale.isFinite && tempoScale > 0)
        ? tempoScale
        : 1.0;
    final clampedLoop = loopRange?.clampToMeasureCount(score.measures.length);
    final startMeasure = clampedLoop?.startMeasureIndex ?? 0;
    final endMeasure =
        clampedLoop?.endMeasureIndex ?? (score.measures.length - 1);

    var activeTs = score.timeSignature;
    var activeBpm = score.initialTempo?.bpm ?? defaultBpm;
    for (var m = 0; m <= startMeasure && m < score.measures.length; m += 1) {
      activeTs = score.measures[m].timeSignature ?? activeTs;
      activeBpm = score.measures[m].tempoMark?.bpm ?? activeBpm;
    }

    final countInTs = activeTs;
    final countInScaledBpm = (activeBpm * safeScale).clamp(15.0, 999.0);
    final countInBeatUs = _beatDurationUs(countInTs.beatType, countInScaledBpm);
    final countInTotalUs = math.min(
      countInTs.beats * countInBeatUs,
      maxScheduleDurationUs,
    );
    final countInDurationMs = countInTotalUs ~/ 1000;
    final beats = _buildCountInBeats(countInTs, countInBeatUs);

    final cursorUs = (score.measures.isNotEmpty && startMeasure <= endMeasure)
        ? _appendMeasureBeats(
            score: score,
            context: (
              startMeasure: startMeasure,
              endMeasure: endMeasure,
              initialTs: countInTs,
              initialBpm: activeBpm,
              safeScale: safeScale,
              initialCursorUs: countInTotalUs,
            ),
            beats: beats,
          )
        : countInTotalUs;

    return MetronomeClock._(
      countInTimeSignature: countInTs,
      effectiveBpm: countInScaledBpm.round(),
      countInDurationMs: countInDurationMs,
      totalDurationMs: cursorUs ~/ 1000,
      beats: beats,
    );
  }

  /// Upper bound (`1 hour`) preventing crafted long scores from stalling Tempo-Mode.
  static const int maxScheduleDurationUs = 3600 * 1000 * 1000;

  static List<MetronomeBeatEvent> _buildCountInBeats(
    TimeSignature ts,
    int beatUs,
  ) {
    return <MetronomeBeatEvent>[
      for (var b = 0; b < ts.beats; b += 1)
        MetronomeBeatEvent(
          beatNumber: b + 1,
          beatsPerMeasure: ts.beats,
          isAccented: b == 0,
          isCountIn: true,
          measureNumber: 0,
          scheduledMs: math.min(b * beatUs, maxScheduleDurationUs) ~/ 1000,
        ),
    ];
  }

  static int _appendMeasureBeats({
    required Score score,
    required ({
      int startMeasure,
      int endMeasure,
      TimeSignature initialTs,
      int initialBpm,
      double safeScale,
      int initialCursorUs,
    })
    context,
    required List<MetronomeBeatEvent> beats,
  }) {
    var activeTs = context.initialTs;
    var activeBpm = context.initialBpm;
    var cursorUs = context.initialCursorUs;
    for (var m = context.startMeasure; m <= context.endMeasure; m += 1) {
      if (cursorUs >= maxScheduleDurationUs) {
        break;
      }
      final measure = score.measures[m];
      activeTs = measure.timeSignature ?? activeTs;
      activeBpm = measure.tempoMark?.bpm ?? activeBpm;
      final scaledBpm = (activeBpm * context.safeScale).clamp(15.0, 999.0);
      final usPerQuarter = 60000000.0 / scaledBpm;
      final beatUs = _beatDurationUs(activeTs.beatType, scaledBpm);
      final rawMeasureUs = _measureDurationUs(measure, usPerQuarter, activeTs);
      final measureUs = math.min(
        rawMeasureUs,
        maxScheduleDurationUs - cursorUs,
      );
      final beatCount = math.max(
        1,
        math.min(activeTs.beats, (measureUs / beatUs).ceil()),
      );
      for (var b = 0; b < beatCount; b += 1) {
        final offsetUs = b * beatUs;
        if (offsetUs >= measureUs) {
          break;
        }
        beats.add(
          MetronomeBeatEvent(
            beatNumber: b + 1,
            beatsPerMeasure: activeTs.beats,
            isAccented: b == 0,
            isCountIn: false,
            measureNumber: measure.measureNumber > 0
                ? measure.measureNumber
                : m + 1,
            scheduledMs: (cursorUs + offsetUs) ~/ 1000,
          ),
        );
      }
      cursorUs += measureUs;
    }
    return cursorUs;
  }

  final TimeSignature countInTimeSignature;
  final int effectiveBpm;
  final int countInDurationMs;
  final int totalDurationMs;
  final List<MetronomeBeatEvent> beats;

  int _nextBeatCursor = 0;

  int get countInBeats => countInTimeSignature.beats;

  void reset() {
    _nextBeatCursor = 0;
  }

  bool isInCountIn(int elapsedMs) =>
      elapsedMs >= 0 && elapsedMs < countInDurationMs;

  /// Returns all un-emitted beats whose `scheduledMs <= elapsedMs`.
  List<MetronomeBeatEvent> pollUpTo(int elapsedMs) {
    if (_nextBeatCursor >= beats.length) {
      return const <MetronomeBeatEvent>[];
    }
    final due = <MetronomeBeatEvent>[];
    while (_nextBeatCursor < beats.length &&
        beats[_nextBeatCursor].scheduledMs <= elapsedMs) {
      due.add(beats[_nextBeatCursor]);
      _nextBeatCursor += 1;
    }
    return due;
  }

  /// Active count-in beat at [elapsedMs], or `null` once performance begins.
  MetronomeBeatEvent? activeCountInBeatAt(int elapsedMs) {
    if (!isInCountIn(elapsedMs)) {
      return null;
    }
    MetronomeBeatEvent? current;
    for (final beat in beats) {
      if (!beat.isCountIn || beat.scheduledMs > elapsedMs) {
        break;
      }
      current = beat;
    }
    return current ??
        (beats.isNotEmpty && beats.first.isCountIn ? beats.first : null);
  }

  static int _beatDurationUs(int beatType, double scaledBpm) {
    final quartersPerBeat = 4.0 / beatType;
    return math.max(1000, (quartersPerBeat * (60000000.0 / scaledBpm)).round());
  }

  static int _measureDurationUs(
    ScoreMeasure measure,
    double usPerQuarter,
    TimeSignature activeTs,
  ) {
    if (measure.slices.isEmpty) {
      return math.min(
        maxScheduleDurationUs,
        math.max(
          1000,
          (activeTs.measureQuarterBeats.toDouble * usPerQuarter).round(),
        ),
      );
    }
    var sumUs = 0;
    for (final slice in measure.slices) {
      final sliceUs = math.max(
        1000,
        (slice.beatDuration.toDouble * usPerQuarter).round(),
      );
      sumUs = math.min(maxScheduleDurationUs, sumUs + sliceUs);
      if (sumUs >= maxScheduleDurationUs) {
        break;
      }
    }
    return sumUs;
  }
}
