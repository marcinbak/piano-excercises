import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/polyphonic_evaluator.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Telemetry event emitted whenever a coalesced MIDI chord is evaluated in Wait-Mode.
final class PracticeEvaluationEvent {
  PracticeEvaluationEvent({
    required this.sliceOrdinal,
    required this.sliceIndex,
    required this.measureIndex,
    required this.measureNumber,
    required this.handMode,
    required this.status,
    required this.clef,
    required Set<MidiNote> expectedPitches,
    required Set<MidiNote> playedPitches,
    required Set<MidiNote> wrongPitches,
    required Set<MidiNote> missingPitches,
    required this.completesScope,
    required this.timestampMs,
  }) : expectedPitches = Set<MidiNote>.unmodifiable(expectedPitches),
       playedPitches = Set<MidiNote>.unmodifiable(playedPitches),
       wrongPitches = Set<MidiNote>.unmodifiable(wrongPitches),
       missingPitches = Set<MidiNote>.unmodifiable(missingPitches);

  final int sliceOrdinal;
  final int sliceIndex;
  final int measureIndex;
  final int measureNumber;
  final HandMode handMode;
  final ChordEvaluationStatus status;
  final Clef clef;
  final Set<MidiNote> expectedPitches;
  final Set<MidiNote> playedPitches;
  final Set<MidiNote> wrongPitches;
  final Set<MidiNote> missingPitches;
  final bool completesScope;
  final int timestampMs;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PracticeEvaluationEvent &&
            other.sliceOrdinal == sliceOrdinal &&
            other.sliceIndex == sliceIndex &&
            other.measureIndex == measureIndex &&
            other.measureNumber == measureNumber &&
            other.handMode == handMode &&
            other.status == status &&
            other.clef == clef &&
            _setEquals(other.expectedPitches, expectedPitches) &&
            _setEquals(other.playedPitches, playedPitches) &&
            _setEquals(other.wrongPitches, wrongPitches) &&
            _setEquals(other.missingPitches, missingPitches) &&
            other.completesScope == completesScope &&
            other.timestampMs == timestampMs);
  }

  @override
  int get hashCode => Object.hash(
    sliceOrdinal,
    sliceIndex,
    measureIndex,
    measureNumber,
    handMode,
    status,
    clef,
    Object.hashAllUnordered(expectedPitches),
    Object.hashAllUnordered(playedPitches),
    Object.hashAllUnordered(wrongPitches),
    Object.hashAllUnordered(missingPitches),
    completesScope,
    timestampMs,
  );
}

bool _setEquals<T>(Set<T> a, Set<T> b) {
  if (identical(a, b)) {
    return true;
  }
  return a.length == b.length && a.containsAll(b);
}
