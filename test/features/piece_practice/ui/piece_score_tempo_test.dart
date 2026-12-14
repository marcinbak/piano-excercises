import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:smufl_notation/smufl_notation.dart';

bool _bravuraLoaded = false;

Future<void> _loadBravura() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (_bravuraLoaded) {
    return;
  }
  final bytes = File('assets/fonts/Bravura.otf').readAsBytesSync();
  final loader = FontLoader('Bravura')
    ..addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  await loader.load();
  _bravuraLoaded = true;
}

class _FakeMidiRepository implements MidiRepository {
  final StreamController<List<MidiDeviceInfo>> devicesController =
      StreamController<List<MidiDeviceInfo>>.broadcast();
  final StreamController<MidiNoteEvent> noteEventsController =
      StreamController<MidiNoteEvent>.broadcast();
  final StreamController<MidiBluetoothStatus> bluetoothController =
      StreamController<MidiBluetoothStatus>.broadcast();

  void emitNoteOn(int number) {
    noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: number,
        velocity: 96,
        isNoteOn: true,
        channel: 0,
        deviceId: 'ble-1',
        timestampMs: 0,
      ),
    );
  }

  void emitNoteOff(int number) {
    noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: number,
        velocity: 0,
        isNoteOn: false,
        channel: 0,
        deviceId: 'ble-1',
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
  Future<List<MidiDeviceInfo>> currentDevices() async =>
      const <MidiDeviceInfo>[];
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

class _RecordingPcmOutput implements PcmAudioOutput {
  @override
  int get sampleRate => 24000;
  int chunks = 0;
  int stops = 0;

  @override
  Future<void> enqueuePcm16Mono(Uint8List pcmBytes) async {
    chunks += 1;
  }

  @override
  Future<void> stop() async {
    stops += 1;
  }

  @override
  Future<void> dispose() async {}
}

Score _tempoQuarterScore() {
  final quarter = DurationValue(base: NoteBaseDuration.quarter);
  return ScoreTimelineReducer.reduce(
    title: 'Tempo Etude',
    initialTempo: TempoMark(120), // 500ms beat, 2000ms count-in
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

GrandStaffScorePainter _findScorePainter(WidgetTester tester) {
  final paints = tester.widgetList<CustomPaint>(
    find.descendant(
      of: find.byKey(const ValueKey<String>('piece_score_viewport')),
      matching: find.byType(CustomPaint),
    ),
  );
  return paints
      .map((w) => w.painter)
      .whereType<GrandStaffScorePainter>()
      .single;
}

void main() {
  setUpAll(_loadBravura);

  testWidgets(
    'PieceScoreScreen runs Tempo-Mode count-in, grades onTime/offBeat/missed on score, and completes mutually exclusively with playback',
    (tester) async {
      final midiRepo = _FakeMidiRepository();
      final pcmOut = _RecordingPcmOutput();
      addTearDown(midiRepo.dispose);

      final score = _tempoQuarterScore();
      final variant = ScoreVariant(
        id: 'v_int',
        pieceId: 'p_tempo',
        difficultyTier: DifficultyTier.intermediate,
        label: 'Intermediate',
        fileName: 'tempo.musicxml',
        storedRelativePath: 'scores/tempo.musicxml',
        importedAtMs: 1,
      );
      final piece = Piece(
        id: 'p_tempo',
        title: 'Tempo Etude',
        artist: 'Tester',
        scale: score.scale,
        variants: <ScoreVariant>[variant],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            midiRepositoryProvider.overrideWithValue(midiRepo),
            pcmAudioOutputProvider.overrideWithValue(pcmOut),
            practiceChordWindowProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            tempoPracticeTickIntervalProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: PieceScoreScreen(
              piece: piece,
              initialVariant: variant,
              initialScore: score,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch Wait -> Tempo -> 1-measure count-in badge appears in header and viewport.
      await tester.tap(
        find.byKey(const ValueKey<String>('tempo_mode_tempo_chip')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('tempo_count_in_indicator')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('viewport_count_in_badge')),
        findsOneWidget,
      );
      expect(pcmOut.chunks, greaterThan(0));

      // Default tolerance for intermediate tier is Standard.
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey<String>('tempo_tolerance_standard')),
            )
            .selected,
        isTrue,
      );

      // Pump through 2000ms count-in.
      await tester.pump(const Duration(milliseconds: 2000));
      expect(
        find.byKey(const ValueKey<String>('viewport_count_in_badge')),
        findsNothing,
      );

      // Slice 0: C4 on time (+20ms).
      midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 20));
      midiRepo.emitNoteOff(60);
      await tester.pump();
      expect(_findScorePainter(tester).sliceHitGrades[0], SliceHitGrade.onTime);

      // Slice 1: D4 offBeat (+140ms past 2500ms).
      await tester.pump(const Duration(milliseconds: 620));
      midiRepo.emitNoteOn(62);
      await tester.pump(const Duration(milliseconds: 20));
      midiRepo.emitNoteOff(62);
      await tester.pump();
      expect(
        _findScorePainter(tester).sliceHitGrades[1],
        SliceHitGrade.offBeat,
      );

      // Skip slice 2 (E4 @ 3000) and hit slice 3 (F4 @ 3500) -> local resync grades 2 missed, 3 onTime.
      await tester.pump(const Duration(milliseconds: 840)); // t = 3500
      midiRepo.emitNoteOn(65);
      await tester.pump(const Duration(milliseconds: 20));
      midiRepo.emitNoteOff(65);
      await tester.pump(const Duration(milliseconds: 520));

      expect(
        _findScorePainter(tester).sliceHitGrades,
        const <int, SliceHitGrade>{
          0: SliceHitGrade.onTime,
          1: SliceHitGrade.offBeat,
          2: SliceHitGrade.missed,
          3: SliceHitGrade.onTime,
        },
      );
      expect(
        find.byKey(const ValueKey<String>('practice_tempo_completed_banner')),
        findsOneWidget,
      );

      // Play Again restarts count-in cleanly.
      await tester.tap(
        find.byKey(const ValueKey<String>('practice_tempo_play_again_button')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('viewport_count_in_badge')),
        findsOneWidget,
      );

      // Starting ScorePlayback pauses Tempo-Mode cleanly.
      await tester.tap(
        find.byKey(const ValueKey<String>('score-play-stop-button')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('tempo_paused_indicator')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('score-play-stop-button')),
      );
      await tester.pump();
    },
  );
}
