import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Pure-Dart polyphonic texture reducer preserving melody/bass lines and tie integrity.
abstract final class ScoreVoiceReducer {
  /// Reduces chord density in [score] according to [mode].
  static Score reduce(Score score, VoiceReductionMode mode) {
    if (mode == VoiceReductionMode.full) {
      return score;
    }

    final filtered = <List<_MutableSlice>>[];
    for (final measure in score.measures) {
      final measureSlices = <_MutableSlice>[];
      for (final slice in measure.slices) {
        final treble = _pickExtremeNote(slice.trebleNotes, highest: true);
        final bass = mode == VoiceReductionMode.melodyOnly
            ? const <ScoreNote>[]
            : _pickExtremeNote(slice.bassNotes, highest: false);
        measureSlices.add(
          _MutableSlice(
            source: slice,
            trebleNotes: List<ScoreNote>.of(treble),
            bassNotes: List<ScoreNote>.of(bass),
          ),
        );
      }
      filtered.add(measureSlices);
    }

    final allSlices = filtered.expand((slices) => slices).toList();
    _sanitizeTies(allSlices, isTreble: true);
    _sanitizeTies(allSlices, isTreble: false);

    var activeKey = score.scale.keySignature;
    final reducedMeasures = <ScoreMeasure>[];
    for (var i = 0; i < score.measures.length; i += 1) {
      final sourceMeasure = score.measures[i];
      if (sourceMeasure.keySignature != null) {
        activeKey = sourceMeasure.keySignature!;
      }
      reducedMeasures.add(
        _rebuildMeasure(
          sourceMeasure,
          filtered[i],
          activeKey: activeKey,
          mode: mode,
        ),
      );
    }

    return Score(
      title: score.title,
      artist: score.artist,
      scale: score.scale,
      timeSignature: score.timeSignature,
      initialTempo: score.initialTempo,
      measures: reducedMeasures,
    );
  }

  static List<ScoreNote> _pickExtremeNote(
    List<ScoreNote> notes, {
    required bool highest,
  }) {
    if (notes.length <= 1) {
      return notes;
    }
    var best = notes.first;
    for (final candidate in notes.skip(1)) {
      if (_isBetterCandidate(candidate, best, highest: highest)) {
        best = candidate;
      }
    }
    return <ScoreNote>[best];
  }

  static bool _isBetterCandidate(
    ScoreNote candidate,
    ScoreNote current, {
    required bool highest,
  }) {
    final pitchDiff = highest
        ? candidate.midiNote.number - current.midiNote.number
        : current.midiNote.number - candidate.midiNote.number;
    if (pitchDiff != 0) {
      return pitchDiff > 0;
    }
    if (candidate.requiresAttack != current.requiresAttack) {
      return candidate.requiresAttack;
    }
    if (candidate.voice != current.voice) {
      return candidate.voice < current.voice;
    }
    return candidate.duration.quarterBeats > current.duration.quarterBeats;
  }

  static void _sanitizeTies(
    List<_MutableSlice> slices, {
    required bool isTreble,
  }) {
    final sliceStarts = _computeSliceStarts(slices);
    _sanitizeTiePass(slices, sliceStarts, isTreble: isTreble, forward: true);
    _sanitizeTiePass(slices, sliceStarts, isTreble: isTreble, forward: false);
  }

  static List<RationalBeats> _computeSliceStarts(List<_MutableSlice> slices) {
    final starts = <RationalBeats>[];
    var beatCursor = const RationalBeats.zero();
    for (final slice in slices) {
      starts.add(beatCursor);
      beatCursor += slice.source.beatDuration;
    }
    return starts;
  }

  static void _sanitizeTiePass(
    List<_MutableSlice> slices,
    List<RationalBeats> sliceStarts, {
    required bool isTreble,
    required bool forward,
  }) {
    // Track expected tie-boundary beat per MIDI pitch so dropped notes or TieType.none never bridge ties.
    final pendingByPitch = <int, RationalBeats>{};
    final step = forward ? 1 : -1;
    final startIdx = forward ? 0 : slices.length - 1;
    for (var s = startIdx; s >= 0 && s < slices.length; s += step) {
      final slice = slices[s];
      final sliceStart = sliceStarts[s];
      final source = isTreble
          ? slice.source.trebleNotes
          : slice.source.bassNotes;
      final list = isTreble ? slice.trebleNotes : slice.bassNotes;
      if (forward) {
        pendingByPitch.removeWhere(
          (_, expectedEnd) => expectedEnd < sliceStart,
        );
      }
      _invalidateMissingEndpoints(
        pendingByPitch,
        source: source,
        surviving: list,
        incoming: forward,
      );
      _rewriteSliceTies(
        list,
        sliceStart: sliceStart,
        pendingByPitch: pendingByPitch,
        forward: forward,
      );
      if (forward) {
        pendingByPitch.removeWhere(
          (_, expectedEnd) => expectedEnd <= sliceStart,
        );
      }
    }
  }

  static void _invalidateMissingEndpoints(
    Map<int, RationalBeats> pendingByPitch, {
    required List<ScoreNote> source,
    required List<ScoreNote> surviving,
    required bool incoming,
  }) {
    for (final srcNote in source) {
      final midi = srcNote.midiNote.number;
      if (pendingByPitch.containsKey(midi) &&
          !_keepsTieEndpoint(surviving, midi, incoming: incoming)) {
        pendingByPitch.remove(midi);
      }
    }
  }

  static void _rewriteSliceTies(
    List<ScoreNote> notes, {
    required RationalBeats sliceStart,
    required Map<int, RationalBeats> pendingByPitch,
    required bool forward,
  }) {
    final endpointToDrop = forward ? TieType.stop : TieType.start;
    final fallbackForContinue = forward ? TieType.start : TieType.stop;
    for (var i = 0; i < notes.length; i += 1) {
      final note = notes[i];
      final midi = note.midiNote.number;
      final expectedEnd = pendingByPitch[midi];
      final matched = forward
          ? expectedEnd == sliceStart
          : expectedEnd == (sliceStart + note.duration.quarterBeats);
      var nextTie = note.tie;
      if (nextTie == endpointToDrop && !matched) {
        nextTie = TieType.none;
      } else if (nextTie == TieType.continueTie && !matched) {
        nextTie = fallbackForContinue;
      }
      if (nextTie != note.tie) {
        notes[i] = _withTie(note, nextTie);
      }
      if (nextTie == fallbackForContinue || nextTie == TieType.continueTie) {
        pendingByPitch[midi] = forward
            ? (sliceStart + note.duration.quarterBeats)
            : sliceStart;
      } else {
        pendingByPitch.remove(midi);
      }
    }
  }

  static bool _keepsTieEndpoint(
    List<ScoreNote> notes,
    int midi, {
    required bool incoming,
  }) {
    for (final note in notes) {
      if (note.midiNote.number != midi) {
        continue;
      }
      final matches = incoming
          ? (note.tie == TieType.stop || note.tie == TieType.continueTie)
          : (note.tie == TieType.start || note.tie == TieType.continueTie);
      if (matches) {
        return true;
      }
    }
    return false;
  }

  static ScoreNote _withTie(ScoreNote note, TieType tie) {
    return ScoreNote(
      staffNote: note.staffNote,
      duration: note.duration,
      tie: tie,
      showAccidental: note.showAccidental,
      voice: note.voice,
      beamGroupId: note.beamGroupId,
    );
  }

  static ScoreMeasure _rebuildMeasure(
    ScoreMeasure sourceMeasure,
    List<_MutableSlice> mutableSlices, {
    required KeySignature activeKey,
    required VoiceReductionMode mode,
  }) {
    final activeAlterations = <(Clef, DiatonicNote, int), Accidental>{};
    final rebuiltSlices = <ScoreSlice>[];

    for (final entry in mutableSlices) {
      final treble = _recomputeAccidentals(
        entry.trebleNotes,
        activeKey: activeKey,
        activeAlterations: activeAlterations,
      );
      final bass = _recomputeAccidentals(
        entry.bassNotes,
        activeKey: activeKey,
        activeAlterations: activeAlterations,
      );
      rebuiltSlices.add(
        ScoreSlice(
          sliceIndex: entry.source.sliceIndex,
          measureNumber: entry.source.measureNumber,
          beatOffset: entry.source.beatOffset,
          beatDuration: entry.source.beatDuration,
          trebleNotes: treble,
          bassNotes: bass,
          trebleRest: entry.source.trebleRest,
          bassRest: mode == VoiceReductionMode.melodyOnly
              ? null
              : entry.source.bassRest,
        ),
      );
    }

    return ScoreMeasure(
      measureNumber: sourceMeasure.measureNumber,
      slices: rebuiltSlices,
      keySignature: sourceMeasure.keySignature,
      timeSignature: sourceMeasure.timeSignature,
      tempoMark: sourceMeasure.tempoMark,
      endsWithDoubleBarline: sourceMeasure.endsWithDoubleBarline,
    );
  }

  static List<ScoreNote> _recomputeAccidentals(
    List<ScoreNote> notes, {
    required KeySignature activeKey,
    required Map<(Clef, DiatonicNote, int), Accidental> activeAlterations,
  }) {
    if (notes.isEmpty) {
      return const <ScoreNote>[];
    }
    return <ScoreNote>[
      for (final note in notes)
        _recomputeNoteAccidental(
          note,
          activeKey: activeKey,
          activeAlterations: activeAlterations,
        ),
    ];
  }

  static ScoreNote _recomputeNoteAccidental(
    ScoreNote note, {
    required KeySignature activeKey,
    required Map<(Clef, DiatonicNote, int), Accidental> activeAlterations,
  }) {
    final staff = note.staffNote;
    final key = (staff.clef, staff.note, staff.octave);
    final currentActive =
        activeAlterations[key] ?? activeKey.defaultAccidentalFor(staff.note);
    final showAccidental =
        note.tie.requiresAttack && staff.accidental != currentActive;
    if (note.tie.requiresAttack) {
      activeAlterations[key] = staff.accidental;
    }
    return ScoreNote(
      staffNote: staff,
      duration: note.duration,
      tie: note.tie,
      showAccidental: showAccidental,
      voice: note.voice,
      beamGroupId: note.beamGroupId,
    );
  }
}

final class _MutableSlice {
  _MutableSlice({
    required this.source,
    required this.trebleNotes,
    required this.bassNotes,
  });

  final ScoreSlice source;
  final List<ScoreNote> trebleNotes;
  final List<ScoreNote> bassNotes;
}
