import 'package:piano_exercises/shared/music/clef.dart';
import 'package:piano_exercises/shared/music/key_pitch_speller.dart';
import 'package:piano_exercises/shared/music/key_signature.dart';
import 'package:piano_exercises/shared/music/midi_note.dart';
import 'package:piano_exercises/shared/music/pitch_class.dart';
import 'package:piano_exercises/shared/music/score.dart';

/// Pure-Dart score transposer targeting natural key signatures (`C Major` / `A Minor`).
abstract final class ScoreTransposer {
  /// Shortest signed semitone shift (`-6..+5`) mapping [keySignature] to `0` fifths.
  static int semitoneShiftToNaturalKey(KeySignature keySignature) {
    if (keySignature.fifths == 0) {
      return 0;
    }
    final offsetFromNatural = (keySignature.fifths * 7) % 12;
    final rawShift = -offsetFromNatural;
    return rawShift < -6 ? rawShift + 12 : rawShift;
  }

  /// Transposes [score] by a constant semitone shift so its initial key becomes `0` fifths.
  ///
  /// Mid-piece key signature changes shift by the same circle-of-fifths delta so
  /// relative modulations remain musically intact.
  static Score transposeToNaturalKey(Score score) {
    final initialFifths = score.scale.keySignature.fifths;
    if (initialFifths == 0) {
      return score;
    }
    final semitoneShift = semitoneShiftToNaturalKey(score.scale.keySignature);
    final deltaFifths = -initialFifths;
    final targetScale = Scale.fromKeySignature(
      KeySignature.cMajor,
      mode: score.scale.mode,
    );
    var activeKey = targetScale.keySignature;
    final measures = <ScoreMeasure>[];

    for (final measure in score.measures) {
      final transposedKey = measure.keySignature == null
          ? null
          : _shiftKeySignature(measure.keySignature!, deltaFifths);
      if (transposedKey != null) {
        activeKey = transposedKey;
      }
      measures.add(
        _transposeMeasure(
          measure,
          semitoneShift: semitoneShift,
          activeKey: activeKey,
          transposedKeySignature: transposedKey,
        ),
      );
    }

    return Score(
      title: score.title,
      artist: score.artist,
      scale: targetScale,
      timeSignature: score.timeSignature,
      initialTempo: score.initialTempo,
      measures: measures,
    );
  }

  static KeySignature _shiftKeySignature(
    KeySignature original,
    int deltaFifths,
  ) {
    var next = original.fifths + deltaFifths;
    while (next > 6) {
      next -= 12;
    }
    while (next < -6) {
      next += 12;
    }
    return KeySignature(next);
  }

  static ScoreMeasure _transposeMeasure(
    ScoreMeasure measure, {
    required int semitoneShift,
    required KeySignature activeKey,
    required KeySignature? transposedKeySignature,
  }) {
    final activeAlterations = <(Clef, DiatonicNote, int), Accidental>{};
    final slices = <ScoreSlice>[];

    for (final slice in measure.slices) {
      final treble = _transposeNotes(
        slice.trebleNotes,
        semitoneShift: semitoneShift,
        activeKey: activeKey,
        activeAlterations: activeAlterations,
      );
      final bass = _transposeNotes(
        slice.bassNotes,
        semitoneShift: semitoneShift,
        activeKey: activeKey,
        activeAlterations: activeAlterations,
      );
      slices.add(
        ScoreSlice(
          sliceIndex: slice.sliceIndex,
          measureNumber: slice.measureNumber,
          beatOffset: slice.beatOffset,
          beatDuration: slice.beatDuration,
          trebleNotes: treble,
          bassNotes: bass,
          trebleRest: slice.trebleRest,
          bassRest: slice.bassRest,
        ),
      );
    }

    return ScoreMeasure(
      measureNumber: measure.measureNumber,
      slices: slices,
      keySignature: transposedKeySignature,
      timeSignature: measure.timeSignature,
      tempoMark: measure.tempoMark,
    );
  }

  static List<ScoreNote> _transposeNotes(
    List<ScoreNote> notes, {
    required int semitoneShift,
    required KeySignature activeKey,
    required Map<(Clef, DiatonicNote, int), Accidental> activeAlterations,
  }) {
    if (notes.isEmpty) {
      return const <ScoreNote>[];
    }
    final result = <ScoreNote>[];
    for (final note in notes) {
      final shiftedMidi = _shiftMidiBounded(note.midiNote, semitoneShift);
      final spelled = KeyPitchSpeller.spellMidiNote(
        shiftedMidi,
        clef: note.staffNote.clef,
        keySignature: activeKey,
      );
      final key = (spelled.clef, spelled.note, spelled.octave);
      final currentActive =
          activeAlterations[key] ??
          activeKey.defaultAccidentalFor(spelled.note);
      final showAccidental =
          note.tie.requiresAttack && spelled.accidental != currentActive;
      // Preserve barline accidental invariant: tied continuations never alter later notes.
      if (note.tie.requiresAttack) {
        activeAlterations[key] = spelled.accidental;
      }
      result.add(
        ScoreNote(
          staffNote: spelled,
          duration: note.duration,
          tie: note.tie,
          showAccidental: showAccidental,
          voice: note.voice,
          beamGroupId: note.beamGroupId,
        ),
      );
    }
    return result;
  }

  static MidiNote _shiftMidiBounded(MidiNote note, int semitoneShift) {
    var number = note.number + semitoneShift;
    while (number < MidiNote.minNumber) {
      number += 12;
    }
    while (number > MidiNote.maxNumber) {
      number -= 12;
    }
    return MidiNote(number);
  }
}
