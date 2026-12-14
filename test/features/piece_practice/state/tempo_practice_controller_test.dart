import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

class _FakeMidiRepo implements MidiRepository {
  final StreamController<List<MidiDeviceInfo>> devicesController =
      StreamController<List<MidiDeviceInfo>>.broadcast();
  final StreamController<MidiNoteEvent> noteEventsController =
      StreamController<MidiNoteEvent>.broadcast();
  final StreamController<MidiBluetoothStatus> bluetoothController =
      StreamController<MidiBluetoothStatus>.broadcast();

  List<MidiDeviceInfo> devices = const <MidiDeviceInfo>[];

  void emitDevices(List<MidiDeviceInfo> next) {
    devices = next;
    devicesController.add(next);
  }

  void emitNoteOn(int number, {String deviceId = 'ble-1'}) {
    noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: number,
        velocity: 96,
        isNoteOn: true,
        channel: 0,
        deviceId: deviceId,
        timestampMs: 0,
      ),
    );
  }

  void emitNoteOff(int number, {String deviceId = 'ble-1'}) {
    noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: number,
        velocity: 0,
        isNoteOn: false,
        channel: 0,
        deviceId: deviceId,
        timestampMs: 0,
      ),
    );
  }

  @override
  Stream<List<MidiDeviceInfo>> get devicesStream => devicesController.stream;
  @override
  Stream<MidiNoteEvent> get noteEventsStream => noteEventsController.stream;
  @override
  Stream<MidiBluetoothStatus> get bluetoothStateStream =>
      bluetoothController.stream;
  @override
  MidiBluetoothStatus get currentBluetoothStatus =>
      MidiBluetoothStatus.poweredOn;
  @override
  Future<List<MidiDeviceInfo>> currentDevices() async => devices;
  @override
  Future<void> startScan() async {}
  @override
  Future<void> stopScan() async {}
  @override
  Future<void> connect(MidiDeviceInfo device) async {}
  @override
  Future<void> disconnect(MidiDeviceInfo device) async {}
  @override
  Future<void> dispose() async {
    await devicesController.close();
    await noteEventsController.close();
    await bluetoothController.close();
  }
}

class _RecordingMidiSink implements MidiOutputSink {
  final List<({int note, int channel, int velocity, String? deviceId})>
  noteOns = <({int note, int channel, int velocity, String? deviceId})>[];
  final List<({int channel, String? deviceId})> allOffs =
      <({int channel, String? deviceId})>[];

  @override
  Future<void> sendNoteOn(
    MidiNote note, {
    int velocity = 96,
    int channel = 0,
    String? deviceId,
  }) async {
    noteOns.add((
      note: note.number,
      channel: channel,
      velocity: velocity,
      deviceId: deviceId,
    ));
  }

  @override
  Future<void> sendNoteOff(
    MidiNote note, {
    int channel = 0,
    String? deviceId,
  }) async {}

  @override
  Future<void> sendAllNotesOff({int channel = 0, String? deviceId}) async {
    allOffs.add((channel: channel, deviceId: deviceId));
  }
}

class _RecordingPcmOutput implements PcmAudioOutput {
  @override
  int get sampleRate => 24000;

  final List<Uint8List> chunks = <Uint8List>[];
  int stopCalls = 0;

  @override
  Future<void> enqueuePcm16Mono(Uint8List pcmBytes) async {
    chunks.add(pcmBytes);
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
  }

  @override
  Future<void> dispose() async {}
}

Score _twoMeasureQuarterScore() {
  final quarter = DurationValue(base: NoteBaseDuration.quarter);
  return ScoreTimelineReducer.reduce(
    title: 'Two Bar Tempo',
    initialTempo: TempoMark(
      120,
    ), // 500ms per beat -> 2000ms count-in + 2000ms bar 1
    initialTimeSignature: TimeSignature(4, 4),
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TempoPracticeController', () {
    testWidgets(
      'plays 1-measure count-in via PCM woodblock, grades hits, pauses Wait-Mode, and cleans up on dispose',
      (tester) async {
        final midiRepo = _FakeMidiRepo();
        final midiSink = _RecordingMidiSink();
        final pcmOut = _RecordingPcmOutput();
        final score = _twoMeasureQuarterScore();

        final container = ProviderContainer(
          overrides: [
            midiRepositoryProvider.overrideWithValue(midiRepo),
            midiOutputSinkProvider.overrideWithValue(midiSink),
            pcmAudioOutputProvider.overrideWithValue(pcmOut),
            practiceChordWindowProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            tempoPracticeTickIntervalProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
        );
        final waitKey = PracticeSessionKey(
          variantId: 'v1',
          score: score,
          routeId: 7,
        );
        final tempoKey = TempoSessionKey(
          variantId: 'v1',
          score: score,
          routeId: 7,
          defaultTolerance: TimingTolerance.standard,
        );
        final pauseSub = container.listen(
          practicePlaybackPausedProvider(7),
          (_, _) {},
        );
        final waitSub = container.listen(
          piecePracticeControllerProvider(waitKey),
          (_, _) {},
        );
        final tempoSub = container.listen(
          tempoPracticeControllerProvider(tempoKey),
          (_, _) {},
        );
        addTearDown(() async {
          tempoSub.close();
          waitSub.close();
          pauseSub.close();
          container.dispose();
          await midiRepo.dispose();
        });

        final tempoCtrl = container.read(
          tempoPracticeControllerProvider(tempoKey).notifier,
        );
        expect(tempoSub.read().isEnabled, isFalse);
        expect(pauseSub.read(), isFalse);

        // Enable Tempo-Mode -> pauses Wait-Mode and starts 4-beat count-in (2000ms).
        tempoCtrl.setEnabled(true);
        expect(pauseSub.read(), isTrue);
        expect(tempoSub.read().status, TempoSessionStatus.countingIn);
        expect(tempoSub.read().countInBeatLabel, 'Count-in 1 / 4');
        expect(pcmOut.chunks, hasLength(1));

        // Wait-Mode must ignore MIDI inputs while Tempo-Mode is active.
        midiRepo.emitNoteOn(61);
        await tester.pump(const Duration(milliseconds: 20));
        midiRepo.emitNoteOff(61);
        expect(waitSub.read().wrongPlayedNotes, isEmpty);

        // Advance through count-in beats 2, 3, 4.
        await tester.pump(const Duration(milliseconds: 1980));
        expect(pcmOut.chunks, hasLength(5)); // 4 count-in + beat 1 of measure 1
        expect(tempoSub.read().status, TempoSessionStatus.playing);
        expect(tempoSub.read().countInBeatLabel, isNull);

        // Play C4 (60) at beat 1 (onTime), skip D4 (62), play E4 (64) at beat 3, F4 (65) at beat 4.
        midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 20));
        midiRepo.emitNoteOff(60);
        expect(tempoSub.read().sliceHitGrades[0], TimingHitGrade.onTime);

        await tester.pump(const Duration(milliseconds: 980)); // now t = 3000ms
        midiRepo.emitNoteOn(64);
        await tester.pump(const Duration(milliseconds: 20));
        midiRepo.emitNoteOff(64);
        expect(tempoSub.read().sliceHitGrades[1], TimingHitGrade.missed);
        expect(tempoSub.read().sliceHitGrades[2], TimingHitGrade.onTime);

        await tester.pump(const Duration(milliseconds: 480)); // now t = 3500ms
        midiRepo.emitNoteOn(65);
        await tester.pump(const Duration(milliseconds: 20));
        midiRepo.emitNoteOff(65);
        await tester.pump(const Duration(milliseconds: 500)); // bar end 4000ms

        final completed = tempoSub.read();
        expect(completed.status, TempoSessionStatus.completed);
        expect(completed.lastSummary?.onTimeCount, 3);
        expect(completed.lastSummary?.missedCount, 1);

        // Disabling Tempo-Mode releases Wait-Mode pause.
        tempoCtrl.setEnabled(false);
        expect(pauseSub.read(), isFalse);
      },
    );

    testWidgets(
      'pauses cleanly on MIDI disconnect and modal/tab pause without false misses, and restarts with count-in on resume',
      (tester) async {
        final midiRepo = _FakeMidiRepo()
          ..devices = const <MidiDeviceInfo>[
            MidiDeviceInfo(
              id: 'ble-1',
              name: 'Roland FP-30X',
              typeLabel: 'BLE',
              isConnected: true,
            ),
          ];
        final midiSink = _RecordingMidiSink();
        final pcmOut = _RecordingPcmOutput();
        final score = _twoMeasureQuarterScore();

        final container = ProviderContainer(
          overrides: [
            midiRepositoryProvider.overrideWithValue(midiRepo),
            midiOutputSinkProvider.overrideWithValue(midiSink),
            pcmAudioOutputProvider.overrideWithValue(pcmOut),
            practiceChordWindowProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            tempoPracticeTickIntervalProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
        );
        final tempoKey = TempoSessionKey(
          variantId: 'v1',
          score: score,
          routeId: 9,
        );
        final sub = container.listen(
          tempoPracticeControllerProvider(tempoKey),
          (_, _) {},
        );
        addTearDown(() async {
          sub.close();
          container.dispose();
          await midiRepo.dispose();
        });

        await tester.pump();
        final ctrl = container.read(
          tempoPracticeControllerProvider(tempoKey).notifier,
        );
        ctrl.setEnabled(true);

        // Connected MIDI routes metronome click to MIDI ch.10 (channel 9, explicit deviceId).
        expect(midiSink.noteOns, hasLength(1));
        expect(midiSink.noteOns.single.channel, 9);
        expect(
          midiSink.noteOns.single.note,
          MetronomeClickSynthesizer.accentedMidiPercussionNote,
        );
        expect(midiSink.noteOns.single.deviceId, 'ble-1');

        // Advance into performance (t = 2000ms) and disconnect MIDI mid-run!
        await tester.pump(const Duration(milliseconds: 2000));
        expect(sub.read().status, TempoSessionStatus.playing);

        midiRepo.emitDevices(const <MidiDeviceInfo>[]);
        await tester.pump();
        expect(sub.read().status, TempoSessionStatus.paused);
        expect(sub.read().isMidiDisconnected, isTrue);
        expect(midiSink.allOffs, isNotEmpty);

        // Stay disconnected 2000ms -> zero false missed errors!
        await tester.pump(const Duration(milliseconds: 2000));
        expect(sub.read().missedCount, 0);
        expect(sub.read().status, TempoSessionStatus.paused);

        // Reconnect MIDI -> restarts cleanly with 1-measure count-in!
        midiRepo.emitDevices(const <MidiDeviceInfo>[
          MidiDeviceInfo(
            id: 'ble-1',
            name: 'Roland FP-30X',
            typeLabel: 'BLE',
            isConnected: true,
          ),
        ]);
        await tester.pump();
        expect(sub.read().status, TempoSessionStatus.countingIn);
        expect(sub.read().isMidiDisconnected, isFalse);
        expect(sub.read().countInBeatLabel, 'Count-in 1 / 4');

        // Modal pause mid-count-in -> pauses and restarts count-in on close.
        container.read(practiceRoutePausedProvider(9).notifier).setPaused(true);
        await tester.pump();
        expect(sub.read().status, TempoSessionStatus.paused);

        container
            .read(practiceRoutePausedProvider(9).notifier)
            .setPaused(false);
        await tester.pump();
        expect(sub.read().status, TempoSessionStatus.countingIn);
        expect(sub.read().countInBeatLabel, 'Count-in 1 / 4');

        // Disposing container cancels timer and flushes audio without throwing.
        sub.close();
        container.dispose();
        await tester.pump(const Duration(milliseconds: 50));
      },
    );
  });
}
