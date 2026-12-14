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
import 'package:piano_exercises/shared/music/music.dart';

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

String _gMajorTwoMeasureXml() {
  return '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work><work-title>Minuet in G</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">
    <measure number="1">
      <attributes><divisions>1</divisions><key><fifths>1</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number="1"><sign>G</sign><line>2</line></clef><clef number="2"><sign>F</sign><line>4</line></clef></attributes>
      <note><pitch><step>G</step><octave>4</octave></pitch><duration>4</duration><type>whole</type><voice>1</voice><staff>1</staff></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>G</step><octave>3</octave></pitch><duration>4</duration><type>whole</type><voice>2</voice><staff>2</staff></note>
    </measure>
    <measure number="2">
      <note><pitch><step>A</step><octave>4</octave></pitch><duration>4</duration><type>whole</type><voice>1</voice><staff>1</staff></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>D</step><octave>3</octave></pitch><duration>4</duration><type>whole</type><voice>2</voice><staff>2</staff></note>
    </measure>
  </part>
</score-partwise>''';
}

void main() {
  setUpAll(_loadBravura);

  testWidgets(
    'GuidedPracticeScreen completes Wait-Mode pass, shows LearningCoachSheet, handles MIDI disconnect, and opens overrides without overflow at 800x360 @ 1.6x',
    (tester) async {
      final midiRepo = _FakeMidiRepository();
      final catalogRepo = InMemoryCatalogRepository();
      final fileStore = InMemoryScoreFileStore();
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await midiRepo.dispose();
        await catalogRepo.close();
        await learningRepo.close();
      });

      await fileStore.saveScoreBytes(
        variantId: 'v1',
        format: ScoreFormat.musicXml,
        bytes: Uint8List.fromList(utf8.encode(_gMajorTwoMeasureXml())),
      );
      final piece = Piece(
        id: 'p1',
        title: 'Minuet in G',
        artist: 'Petzold',
        scale: Scale.fromKeySignature(const KeySignature(1)),
        variants: <ScoreVariant>[
          ScoreVariant(
            id: 'v1',
            pieceId: 'p1',
            difficultyTier: DifficultyTier.beginner,
            label: 'Original',
            fileName: 'minuet.musicxml',
            storedRelativePath: 'scores/v1.musicxml',
            importedAtMs: 1,
          ),
        ],
      );
      await catalogRepo.createPiece(piece);

      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            midiRepositoryProvider.overrideWithValue(midiRepo),
            catalogRepositoryProvider.overrideWithValue(catalogRepo),
            scoreFileStoreProvider.overrideWithValue(fileStore),
            scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
            scoreSerializerProvider.overrideWithValue(
              const MusicXmlScoreSerializer(),
            ),
            learningRepositoryProvider.overrideWithValue(learningRepo),
            practiceChordWindowProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            practiceSuccessHoldDurationProvider.overrideWithValue(
              Duration.zero,
            ),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: GuidedPracticeScreen(piece: piece),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Stage 1 for G major is White Keys · Melody · RH (transposed +5 semitones: G4 -> C5 = 72, A4 -> D5 = 74).
      expect(
        find.byKey(const ValueKey<String>('learning_stage_pill')),
        findsOneWidget,
      );
      expect(find.textContaining('White Keys'), findsWidgets);
      expect(find.byType(PieceScoreViewport), findsOneWidget);

      // Mid-run MIDI disconnect displays warning banner, reconnect clears it.
      midiRepo.emitDevices(const <MidiDeviceInfo>[]);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('learning_midi_disconnect_banner')),
        findsOneWidget,
      );
      midiRepo.emitDevices(const <MidiDeviceInfo>[
        MidiDeviceInfo(
          id: 'ble-1',
          name: 'Digital Piano',
          typeLabel: 'BLE',
          isConnected: true,
        ),
      ]);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('learning_midi_disconnect_banner')),
        findsNothing,
      );

      // Play White Keys C5 (72) then D5 (74) to complete Pass 1 -> Coach sheet pops up.
      midiRepo.emitNoteOn(72);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(72);
      await tester.pump();
      midiRepo.emitNoteOn(74);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(74);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('coach_sheet_headline')),
        findsOneWidget,
      );
      expect(find.text('Pass 1 of 2 Clean'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('coach_primary_action_button')),
      );
      await tester.pumpAndSettle();

      // Open Stage & Override sheet and jump to Stage 2 (Original Melody RH) at compact 800x360 @ 1.6x.
      await tester.tap(
        find.byKey(const ValueKey<String>('learning_stage_override_button')),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final stage1Finder = find.byKey(
        const ValueKey<String>('override_stage_1'),
      );
      await tester.scrollUntilVisible(
        stage1Finder,
        120,
        scrollable: find.descendant(
          of: find.byType(LearningStageOverrideSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(stage1Finder);
      await tester.pumpAndSettle();
      expect(find.textContaining('Stage 2/'), findsOneWidget);
    },
  );

  testWidgets(
    'GuidedPracticeScreen renders status.error banner without crashing when score file is missing',
    (tester) async {
      final catalogRepo = InMemoryCatalogRepository();
      final fileStore = InMemoryScoreFileStore(); // intentionally missing file!
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await catalogRepo.close();
        await learningRepo.close();
      });

      final piece = Piece(
        id: 'p_bad',
        title: 'Missing File',
        artist: '',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        variants: <ScoreVariant>[
          ScoreVariant(
            id: 'v_bad',
            pieceId: 'p_bad',
            difficultyTier: DifficultyTier.beginner,
            label: 'Easy',
            fileName: 'missing.musicxml',
            storedRelativePath: 'scores/missing.musicxml',
            importedAtMs: 1,
          ),
        ],
      );
      await catalogRepo.createPiece(piece);

      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogRepositoryProvider.overrideWithValue(catalogRepo),
            scoreFileStoreProvider.overrideWithValue(fileStore),
            scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
            learningRepositoryProvider.overrideWithValue(learningRepo),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: GuidedPracticeScreen(piece: piece),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learning_error_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('learning_error_retry_button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('learning_error_remove_button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'GuidedPracticeScreen presents deferred LearningCoachSheet after override modal closes instead of deadlocking coachPaused',
    (tester) async {
      final midiRepo = _FakeMidiRepository();
      final catalogRepo = InMemoryCatalogRepository();
      final fileStore = InMemoryScoreFileStore();
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await midiRepo.dispose();
        await catalogRepo.close();
        await learningRepo.close();
      });

      await fileStore.saveScoreBytes(
        variantId: 'v1',
        format: ScoreFormat.musicXml,
        bytes: Uint8List.fromList(utf8.encode(_gMajorTwoMeasureXml())),
      );
      final piece = Piece(
        id: 'p_modal',
        title: 'Minuet in G',
        artist: 'Petzold',
        scale: Scale.fromKeySignature(const KeySignature(1)),
        variants: <ScoreVariant>[
          ScoreVariant(
            id: 'v1',
            pieceId: 'p_modal',
            difficultyTier: DifficultyTier.beginner,
            label: 'Original',
            fileName: 'minuet.musicxml',
            storedRelativePath: 'scores/v1.musicxml',
            importedAtMs: 1,
          ),
        ],
      );
      await catalogRepo.createPiece(piece);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            midiRepositoryProvider.overrideWithValue(midiRepo),
            catalogRepositoryProvider.overrideWithValue(catalogRepo),
            scoreFileStoreProvider.overrideWithValue(fileStore),
            scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
            scoreSerializerProvider.overrideWithValue(
              const MusicXmlScoreSerializer(),
            ),
            learningRepositoryProvider.overrideWithValue(learningRepo),
            practiceChordWindowProvider.overrideWithValue(
              const Duration(milliseconds: 20),
            ),
            practiceSuccessHoldDurationProvider.overrideWithValue(
              const Duration(milliseconds: 500),
            ),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: GuidedPracticeScreen(piece: piece),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Match slice 0 (C5 = 72) cleanly.
      midiRepo.emitNoteOn(72);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(72);
      await tester.pump(const Duration(milliseconds: 500));

      // Match final slice (D5 = 74) -> starts 500ms hold, then open Override sheet immediately!
      midiRepo.emitNoteOn(74);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(74);
      await tester.tap(
        find.byKey(const ValueKey<String>('learning_stage_override_button')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LearningStageOverrideSheet), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('coach_sheet_headline')),
        findsNothing,
      );

      // Dismiss override modal without choosing an action -> deferred CoachSheet must open!
      Navigator.of(tester.element(find.byType(LearningStageOverrideSheet)))
          .pop();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('coach_sheet_headline')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('coach_primary_action_button')),
      );
      await tester.pumpAndSettle();

      // Verify Wait-Mode MIDI is unpaused and Pass 2 can also complete cleanly.
      midiRepo.emitNoteOn(72);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(72);
      await tester.pump(const Duration(milliseconds: 500));
      midiRepo.emitNoteOn(74);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(74);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('coach_sheet_headline')),
        findsOneWidget,
      );
      expect(find.text('Stage Complete!'), findsOneWidget);
    },
  );
}
