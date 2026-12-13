import 'package:piano_exercises/shared/music/music.dart';

/// Structured mistake or hesitation log entry stored for future dynamic drills.
final class PracticeMistakeEvent {
  PracticeMistakeEvent({
    required this.id,
    required this.planId,
    required this.pieceId,
    required this.variantId,
    required this.stageKey,
    required this.sectionKey,
    required this.measureIndex,
    required this.sliceIndex,
    required this.clef,
    required List<int> expectedMidiNotes,
    required List<int> playedMidiNotes,
    required this.hesitationMs,
    this.timingOffsetMs,
    required this.occurredAtMs,
  }) : expectedMidiNotes = List<int>.unmodifiable(expectedMidiNotes),
       playedMidiNotes = List<int>.unmodifiable(playedMidiNotes);

  final String id;
  final String planId;
  final String pieceId;
  final String variantId;
  final String stageKey;
  final String sectionKey;
  final int measureIndex;
  final int sliceIndex;
  final Clef clef;
  final List<int> expectedMidiNotes;
  final List<int> playedMidiNotes;
  final int hesitationMs;
  final int? timingOffsetMs;
  final int occurredAtMs;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is PracticeMistakeEvent &&
            other.id == id &&
            other.planId == planId &&
            other.pieceId == pieceId &&
            other.variantId == variantId &&
            other.stageKey == stageKey &&
            other.sectionKey == sectionKey &&
            other.measureIndex == measureIndex &&
            other.sliceIndex == sliceIndex &&
            other.clef == clef &&
            _intsEqual(other.expectedMidiNotes, expectedMidiNotes) &&
            _intsEqual(other.playedMidiNotes, playedMidiNotes) &&
            other.hesitationMs == hesitationMs &&
            other.timingOffsetMs == timingOffsetMs &&
            other.occurredAtMs == occurredAtMs);
  }

  @override
  int get hashCode => Object.hash(
    id,
    planId,
    pieceId,
    variantId,
    stageKey,
    sectionKey,
    measureIndex,
    sliceIndex,
    clef,
    Object.hashAll(expectedMidiNotes),
    Object.hashAll(playedMidiNotes),
    hesitationMs,
    timingOffsetMs,
    occurredAtMs,
  );
}

bool _intsEqual(List<int> a, List<int> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i += 1) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
