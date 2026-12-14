import 'dart:async';

import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_practice/domain/metronome_clock.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Dispatches Tempo-Mode metronome clicks to `24000 Hz` PCM speaker or MIDI ch.10 and flushes cleanly.
final class TempoMetronomeDispatcher {
  TempoMetronomeDispatcher({
    required this.clickSynth,
    required this.pcmOutput,
    required this.midiSink,
  });

  final MetronomeClickSynthesizer clickSynth;
  final PcmAudioOutput pcmOutput;
  final MidiOutputSink midiSink;

  bool _usedMidiClick = false;
  bool _usedPcmClick = false;
  int? _lastMidiClickNote;
  List<String> _midiClickDeviceIds = const <String>[];

  /// Emits [beat] via MIDI channel 10 percussion when connected & routed, else PCM woodblock.
  void emitBeat(
    MetronomeBeatEvent beat, {
    required PlaybackOutputMode outputMode,
    required List<MidiDeviceInfo> connectedDevices,
  }) {
    final useMidi =
        connectedDevices.isNotEmpty &&
        (outputMode == PlaybackOutputMode.auto ||
            outputMode == PlaybackOutputMode.piano);
    if (useMidi) {
      _sendMidiClick(
        accented: beat.isAccented,
        deviceIds: connectedDevices.map((d) => d.id).toList(growable: false),
      );
      return;
    }
    _usedPcmClick = true;
    final pcm = clickSynth.synthesizeClick(accented: beat.isAccented);
    unawaited(pcmOutput.enqueuePcm16Mono(pcm));
  }

  /// Stops queued PCM buffers and/or releases any active MIDI ch.10 click voice.
  void flush({required bool flushPcm, required bool flushMidiClick}) {
    if (flushMidiClick && _usedMidiClick) {
      _releasePendingMidiClick();
      for (final id in _midiClickDeviceIds) {
        unawaited(
          midiSink.sendAllNotesOff(
            channel: MetronomeClickSynthesizer.midiPercussionChannel,
            deviceId: id,
          ),
        );
      }
      _usedMidiClick = false;
      _midiClickDeviceIds = const <String>[];
    }
    if (flushPcm && _usedPcmClick) {
      unawaited(pcmOutput.stop());
      _usedPcmClick = false;
    }
  }

  void _sendMidiClick({
    required bool accented,
    required List<String> deviceIds,
  }) {
    _releasePendingMidiClick();
    final noteNumber = accented
        ? MetronomeClickSynthesizer.accentedMidiPercussionNote
        : MetronomeClickSynthesizer.regularMidiPercussionNote;
    final note = MidiNote.fromNumber(noteNumber);
    final velocity = accented ? 110 : 78;
    _usedMidiClick = true;
    _lastMidiClickNote = noteNumber;
    _midiClickDeviceIds = deviceIds;
    for (final id in deviceIds) {
      unawaited(
        midiSink.sendNoteOn(
          note,
          velocity: velocity,
          channel: MetronomeClickSynthesizer.midiPercussionChannel,
          deviceId: id,
        ),
      );
    }
  }

  void _releasePendingMidiClick() {
    final prevNote = _lastMidiClickNote;
    if (prevNote == null) {
      return;
    }
    final note = MidiNote.fromNumber(prevNote);
    for (final id in _midiClickDeviceIds) {
      unawaited(
        midiSink.sendNoteOff(
          note,
          channel: MetronomeClickSynthesizer.midiPercussionChannel,
          deviceId: id,
        ),
      );
    }
    _lastMidiClickNote = null;
  }
}
