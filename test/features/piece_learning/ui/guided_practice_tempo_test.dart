import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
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

  List<MidiDeviceInfo> devices = const <MidiDeviceInfo>[
    MidiDeviceInfo(
      id: 'ble-1',
      name: 'Digital Piano',
      typeLabel: 'BLE',
      isConnected: true,
    ),
  ];

  void emitDevices(List<MidiDeviceInfo> next) {
    devices = next;
    devicesController.add(next);
  }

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

class _StubMidiOutputSink implements MidiOutputSink {
  @override
  Future<void> sendNoteOn(
    MidiNote note, {
    int velocity = 96,
    int channel = 0,
    String? deviceId,
  }) async {}

  @override
  Future<void> sendNoteOff(
    MidiNote note, {
    int channel = 0,
    String? deviceId,
  }) async {}

  @override
  Future<void> sendAllNotesOff({int channel = 0, String? deviceId}) async {}
}

class _StubPcmOutput implements PcmAudioOutput {
  @override
  int get sampleRate => 24000;

  @override
  Future<void> enqueuePcm16Mono(Uint8List pcmBytes) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {}
}

String _cMajorTwoQuarterBarXml() {
  return '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work><work-title>Quarter Etude</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes>
        <divisions>1</divisions>
        <key><fifths>0</fifths></key>
        <time><beats>4</beats><beat-type>4</beat-type></time>
        <staves>2</staves>
        <clef number="1"><sign>G</sign><line>2</line></clef>
        <clef number="2"><sign>F</sign><line>4</line></clef>
      </attributes>
      <direction placement="above">
        <direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>120</per-minute></metronome></direction-type>
        <sound tempo="120"/>
      </direction>
      <note><pitch><step>C</step><octave>4</octave></pitch><duration>2</duration><type>half</type><voice>1</voice><staff>1</staff></note>
      <note><pitch><step>D</step><octave>4</octave></pitch><duration>2</duration><type>half</type><voice>1</voice><staff>1</staff></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type><voice>2</voice><staff>2</staff></note>
    </measure>
    <measure number="2">
      <note><pitch><step>E</step><octave>4</octave></pitch><duration>4</duration><type>whole</type><voice>1</voice><staff>1</staff></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>G</step><octave>2</octave></pitch><duration>4</duration><type>whole</type><voice>2</voice><staff>2</staff></note>
    </measure>
  </part>
</score-partwise>''';
}

GrandStaffScorePainter _findScorePainter(WidgetTester tester) {
  final customPaints = tester.widgetList<CustomPaint>(find.byType(CustomPaint));
  for (final cp in customPaints) {
    final painter = cp.painter;
    if (painter is GrandStaffScorePainter) {
      return painter;
    }
  }
  throw TestFailure('Expected GrandStaffScorePainter in GuidedPracticeScreen');
}

Future<
  ({
    _FakeMidiRepository midiRepo,
    InMemoryCatalogRepository catalogRepo,
    InMemoryLearningRepository learningRepo,
    Piece piece,
  })
>
_pumpGuidedTempoScreen(
  WidgetTester tester, {
  required Size viewportSize,
  bool disableAnimations = false,
}) async {
  final midiRepo = _FakeMidiRepository();
  final catalogRepo = InMemoryCatalogRepository();
  final fileStore = InMemoryScoreFileStore();
  final learningRepo = InMemoryLearningRepository();

  await fileStore.saveScoreBytes(
    variantId: 'v1',
    format: ScoreFormat.musicXml,
    bytes: Uint8List.fromList(utf8.encode(_cMajorTwoQuarterBarXml())),
  );
  final piece = Piece(
    id: 'p1',
    title: 'Quarter Etude',
    artist: 'Tester',
    scale: Scale.fromKeySignature(KeySignature.cMajor),
    variants: <ScoreVariant>[
      ScoreVariant(
        id: 'v1',
        pieceId: 'p1',
        difficultyTier: DifficultyTier.intermediate,
        label: 'Original',
        fileName: 'etude.musicxml',
        storedRelativePath: 'scores/v1.musicxml',
        importedAtMs: 1,
      ),
    ],
  );
  await catalogRepo.createPiece(piece);

  tester.view.physicalSize = viewportSize;
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = 1.6;
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await midiRepo.dispose();
    await catalogRepo.close();
    await learningRepo.close();
  });

  final widget = ProviderScope(
    overrides: [
      midiRepositoryProvider.overrideWithValue(midiRepo),
      midiOutputSinkProvider.overrideWithValue(_StubMidiOutputSink()),
      pcmAudioOutputProvider.overrideWithValue(_StubPcmOutput()),
      catalogRepositoryProvider.overrideWithValue(catalogRepo),
      scoreFileStoreProvider.overrideWithValue(fileStore),
      scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
      scoreSerializerProvider.overrideWithValue(
        const MusicXmlScoreSerializer(),
      ),
      learningRepositoryProvider.overrideWithValue(learningRepo),
      practiceClockMsProvider.overrideWithValue(() => 0),
      tempoPracticeTickIntervalProvider.overrideWithValue(
        const Duration(milliseconds: 20),
      ),
      practiceChordWindowProvider.overrideWithValue(
        const Duration(milliseconds: 20),
      ),
      practiceSuccessHoldDurationProvider.overrideWithValue(Duration.zero),
    ],
    child: MaterialApp(
      theme: buildMidnightConservatoryDarkTheme(),
      home: disableAnimations
          ? Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(disableAnimations: true),
                child: GuidedPracticeScreen(piece: piece),
              ),
            )
          : GuidedPracticeScreen(piece: piece),
    ),
  );

  await tester.pumpWidget(widget);
  await tester.pumpAndSettle();

  return (
    midiRepo: midiRepo,
    catalogRepo: catalogRepo,
    learningRepo: learningRepo,
    piece: piece,
  );
}

void main() {
  setUpAll(_loadBravura);

  testWidgets(
    'GuidedPracticeScreen shows Tempo controls, paints SliceHitGrades under disableAnimations, offers 2-fail Wait-Mode fallback & banner at 360x640 @ 1.6x',
    (tester) async {
      final h = await _pumpGuidedTempoScreen(
        tester,
        viewportSize: const Size(360, 640),
        disableAnimations: true,
      );

      // Switch to Tempo Mode.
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
      expect(
        find.byKey(const ValueKey<String>('learning_tempo_ramp_strip')),
        findsOneWidget,
      );

      // Pump past 2000ms count-in and hit Slice 0 cleanly, Slice 1 +140ms offBeat, miss Slice 2.
      await tester.pump(const Duration(milliseconds: 2000));
      h.midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 20));
      h.midiRepo.emitNoteOff(60);
      await tester.pump();

      final painterAfterHit = _findScorePainter(tester);
      expect(painterAfterHit.disableAnimations, isTrue);
      expect(painterAfterHit.sliceHitGrades[0], SliceHitGrade.onTime);

      await tester.pump(const Duration(milliseconds: 1120)); // beat 3 + 140ms
      h.midiRepo.emitNoteOn(62);
      await tester.pump(const Duration(milliseconds: 20));
      h.midiRepo.emitNoteOff(62);
      await tester.pump();
      expect(
        _findScorePainter(tester).sliceHitGrades[1],
        SliceHitGrade.offBeat,
      );

      // Complete loop -> fails (1 missed out of 3 = 67% < 85%) -> coach sheet shows ramp progress.
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('coach_tempo_ramp_progress')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('coach_wait_mode_fallback_button')),
        findsNothing,
      );

      // Apply primary CTA (Loop at 70%).
      await tester.tap(
        find.byKey(const ValueKey<String>('coach_primary_action_button')),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));

      // 2nd consecutive fail (no notes played across 70% count-in + 2 bars).
      final bar70Ms = (2000 * 100 / 70).round();
      await tester.pump(Duration(milliseconds: bar70Ms * 3 + 300));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('coach_wait_mode_fallback_button')),
        findsOneWidget,
      );

      // Scroll inside LearningCoachSheet to Repeat Current Section, dismiss, then tap banner CTA.
      final retryBtn = find.byKey(
        const ValueKey<String>('coach_retry_section_button'),
      );
      await tester.ensureVisible(retryBtn);
      await tester.pump();
      await tester.tap(retryBtn);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byKey(const ValueKey<String>('learning_wait_fallback_banner')),
        findsOneWidget,
      );

      final bannerBtn = find.byKey(
        const ValueKey<String>('learning_wait_fallback_button'),
      );
      await tester.ensureVisible(bannerBtn);
      await tester.pump();
      await tester.tap(bannerBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('learning_wait_fallback_banner')),
        findsNothing,
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const ValueKey<String>('tempo_mode_wait_chip')),
            )
            .selected,
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'GuidedPracticeScreen renders cleanly at 800x360 @ 1.6x, handles MIDI disconnect, and displays Tempo Mastered badge at 100%',
    (tester) async {
      final h = await _pumpGuidedTempoScreen(
        tester,
        viewportSize: const Size(800, 360),
      );

      await tester.tap(
        find.byKey(const ValueKey<String>('tempo_mode_tempo_chip')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('learning_tempo_mastered_badge')),
        findsNothing,
      );

      // Mid-run MIDI disconnect pauses cleanly with banner, reconnect restores count-in.
      await tester.pump(const Duration(milliseconds: 2000));
      h.midiRepo.emitDevices(const <MidiDeviceInfo>[]);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('learning_midi_disconnect_banner')),
        findsOneWidget,
      );

      h.midiRepo.emitDevices(const <MidiDeviceInfo>[
        MidiDeviceInfo(
          id: 'ble-1',
          name: 'Digital Piano',
          typeLabel: 'BLE',
          isConnected: true,
        ),
      ]);
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('tempo_count_in_indicator')),
        findsOneWidget,
      );

      // Play clean 100% run: count-in 2000ms, then C4@0ms, D4@1000ms, E4@2000ms.
      await tester.pump(const Duration(milliseconds: 2000));
      h.midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 20));
      h.midiRepo.emitNoteOff(60);
      await tester.pump(const Duration(milliseconds: 980));
      h.midiRepo.emitNoteOn(62);
      await tester.pump(const Duration(milliseconds: 20));
      h.midiRepo.emitNoteOff(62);
      await tester.pump(const Duration(milliseconds: 980));
      h.midiRepo.emitNoteOn(64);
      await tester.pump(const Duration(milliseconds: 20));
      h.midiRepo.emitNoteOff(64);
      await tester.pump(const Duration(milliseconds: 2100));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(
        find.byKey(const ValueKey<String>('learning_tempo_mastered_badge')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('coach_tempo_ramp_progress')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('coach_primary_action_button')),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.textContaining('Stage 2/'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
