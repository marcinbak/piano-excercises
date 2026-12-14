import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/shared/music/music.dart';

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

String _eightMeasureXml({int measureCount = 8}) {
  final measures = StringBuffer();
  for (var m = 1; m <= measureCount; m += 1) {
    final step = m <= 4 ? 'C' : 'D';
    measures.write('''
    <measure number="$m">
      ${m == 1 ? '<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number="1"><sign>G</sign><line>2</line></clef><clef number="2"><sign>F</sign><line>4</line></clef></attributes>' : ''}
      <note><pitch><step>$step</step><octave>4</octave></pitch><duration>4</duration><type>whole</type><voice>1</voice><staff>1</staff></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type><voice>2</voice><staff>2</staff></note>
    </measure>''');
  }
  return '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work><work-title>Eight Bar Study</work-title></work>
  <part-list><score-part id="P1"><part-name>Piano</part-name></score-part></part-list>
  <part id="P1">$measures</part>
</score-partwise>''';
}

Future<
  ({
    ProviderContainer container,
    ProviderSubscription<LearningSessionState> sub,
    LearningSessionController controller,
    _FakeMidiRepository midiRepo,
    InMemoryCatalogRepository catalogRepo,
    InMemoryScoreFileStore fileStore,
    LearningRepository learningRepo,
    Piece piece,
    void Function(int) setPracticeClock,
  })
>
_setupHarness(
  WidgetTester tester, {
  int measureCount = 8,
  Duration holdDuration = Duration.zero,
  LearningRepository? customLearningRepo,
}) async {
  final midiRepo = _FakeMidiRepository();
  final catalogRepo = InMemoryCatalogRepository();
  final fileStore = InMemoryScoreFileStore();
  final learningRepo = customLearningRepo ?? InMemoryLearningRepository();
  var practiceClock = 100;
  var wallClock = 1000;
  var idCounter = 0;

  final bytes = Uint8List.fromList(
    utf8.encode(_eightMeasureXml(measureCount: measureCount)),
  );
  await fileStore.saveScoreBytes(
    variantId: 'v1',
    format: ScoreFormat.musicXml,
    bytes: bytes,
  );
  final piece = Piece(
    id: 'p1',
    title: 'Eight Bar Study',
    artist: 'Tester',
    scale: Scale.fromKeySignature(KeySignature.cMajor),
    variants: <ScoreVariant>[
      ScoreVariant(
        id: 'v1',
        pieceId: 'p1',
        difficultyTier: DifficultyTier.beginner,
        label: 'Standard',
        fileName: 'eight.musicxml',
        storedRelativePath: 'scores/v1.musicxml',
        importedAtMs: 1,
      ),
    ],
  );
  await catalogRepo.createPiece(piece);

  final container = ProviderContainer(
    overrides: [
      midiRepositoryProvider.overrideWithValue(midiRepo),
      catalogRepositoryProvider.overrideWithValue(catalogRepo),
      scoreFileStoreProvider.overrideWithValue(fileStore),
      scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
      scoreSerializerProvider.overrideWithValue(
        const MusicXmlScoreSerializer(),
      ),
      learningRepositoryProvider.overrideWithValue(learningRepo),
      practiceClockMsProvider.overrideWithValue(() => practiceClock),
      learningClockMsProvider.overrideWithValue(() => wallClock++),
      learningIdGeneratorProvider.overrideWithValue(() => 'id_${++idCounter}'),
      practiceChordWindowProvider.overrideWithValue(
        const Duration(milliseconds: 20),
      ),
      practiceSuccessHoldDurationProvider.overrideWithValue(holdDuration),
    ],
  );

  final key = LearningSessionKey(piece: piece, routeId: 1);
  final sub = container.listen(
    learningSessionControllerProvider(key),
    (_, _) {},
  );
  addTearDown(() async {
    sub.close();
    container.dispose();
    await midiRepo.dispose();
    await catalogRepo.close();
    await learningRepo.close();
  });

  await tester.pump();
  await tester.pump();
  await tester.pump();

  return (
    container: container,
    sub: sub,
    controller: container.read(learningSessionControllerProvider(key).notifier),
    midiRepo: midiRepo,
    catalogRepo: catalogRepo,
    fileStore: fileStore,
    learningRepo: learningRepo,
    piece: piece,
    setPracticeClock: (int ms) => practiceClock = ms,
  );
}

void main() {
  testWidgets(
    'runs Wait-Mode 2 clean passes to master Bars 1-4 and logs weak spots + mistakes on failures',
    (tester) async {
      final h = await _setupHarness(tester);
      expect(h.sub.read().isLoading, isFalse);
      expect(h.sub.read().activeStage?.title, 'Melody \u00b7 RH');
      expect(h.sub.read().activeSection?.label, 'Bars 1–4');

      // Pass 1 clean on Bars 1-4 (4x C4 = MIDI 60).
      for (var i = 0; i < 4; i += 1) {
        h.setPracticeClock(200 + i * 200);
        h.midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(60);
        await tester.pump();
      }
      await tester.pump();

      expect(
        h.sub.read().pendingCoachResult?.actionKind,
        CoachActionKind.repeatForMastery,
      );
      await h.controller.applyCoachRecommendation();
      await tester.pump();

      // Pass 2 clean on Bars 1-4 -> mastered, moves to Bars 5-8.
      for (var i = 0; i < 4; i += 1) {
        h.setPracticeClock(1200 + i * 200);
        h.midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(60);
        await tester.pump();
      }
      await tester.pump();

      final pass2Coach = h.sub.read().pendingCoachResult;
      expect(pass2Coach?.sectionJustMastered, isTrue);
      expect(pass2Coach?.actionKind, CoachActionKind.advanceToNextSection);
      expect(pass2Coach?.targetSection.label, 'Bars 5–8');

      await h.controller.applyCoachRecommendation();
      await tester.pump();
      expect(h.sub.read().activeSection?.label, 'Bars 5–8');

      // Fail Bars 5-8 (target D4 = 62) with 2 wrong notes (60) + >1500ms hesitation stall.
      h.setPracticeClock(2200);
      h.midiRepo.emitNoteOn(60); // wrong
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(60);
      await tester.pump();

      h.setPracticeClock(2400);
      h.midiRepo.emitNoteOn(60); // wrong
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(60);
      await tester.pump();

      h.setPracticeClock(4100); // > 1500ms stall on first slice!
      for (var i = 0; i < 4; i += 1) {
        h.setPracticeClock(4100 + i * 200);
        h.midiRepo.emitNoteOn(62);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(62);
        await tester.pump();
      }
      await tester.pump();

      final weakCoach = h.sub.read().pendingCoachResult;
      expect(weakCoach?.actionKind, CoachActionKind.practiceWeakSection);
      expect(weakCoach?.targetSection.label, 'Bars 5–8');

      final persistedPlan = await h.learningRepo.getPlanForPiece('p1');
      expect(persistedPlan?.plan.weakStartMeasureIndex, 4);
      expect(persistedPlan?.plan.weakEndMeasureIndex, 7);
      final mistakes = await h.learningRepo.listMistakeEvents(pieceId: 'p1');
      expect(mistakes, isNotEmpty);
      expect(mistakes.first.expectedMidiNotes, [62]);
    },
  );

  testWidgets(
    'pauses hesitation and evaluation on mid-run MIDI disconnect without false stalls and re-anchors on score shrink',
    (tester) async {
      final h = await _setupHarness(tester);
      expect(h.sub.read().isMidiDisconnected, isFalse);

      // Slice 0 played cleanly at 300ms.
      h.setPracticeClock(300);
      h.midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(60);
      await tester.pump();

      // Mid-run MIDI disconnect at 500ms for 6000ms.
      h.setPracticeClock(500);
      h.midiRepo.emitDevices(const <MidiDeviceInfo>[]);
      await tester.pump();
      expect(h.sub.read().isMidiDisconnected, isTrue);

      // Stray note during disconnect must be ignored.
      h.midiRepo.emitNoteOn(65);
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(65);
      expect(h.sub.read().wrongNotesCount, 0);

      // Reconnect at 6500ms -> active elapsed on slice 1 is only 200ms + 200ms = 400ms (0 stalls).
      h.setPracticeClock(6500);
      h.midiRepo.emitDevices(const <MidiDeviceInfo>[
        MidiDeviceInfo(
          id: 'ble-1',
          name: 'Digital Piano',
          typeLabel: 'BLE',
          isConnected: true,
        ),
      ]);
      await tester.pump();
      expect(h.sub.read().isMidiDisconnected, isFalse);

      for (var i = 1; i < 4; i += 1) {
        h.setPracticeClock(6500 + i * 200);
        h.midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(60);
        await tester.pump();
      }
      await tester.pump();

      final coach = h.sub.read().pendingCoachResult;
      expect(coach?.summary.stallsCount, 0);
      expect(coach?.summary.isCleanPass, isTrue);

      // Edit catalog score to shrink from 8 bars to 2 bars -> re-anchors safely without crash!
      await h.fileStore.saveScoreBytes(
        variantId: 'v1',
        format: ScoreFormat.musicXml,
        bytes: Uint8List.fromList(
          utf8.encode(_eightMeasureXml(measureCount: 2)),
        ),
      );
      h.container.read(catalogMutationVersionProvider.notifier).bump();
      for (var i = 0; i < 6; i += 1) {
        await tester.pump(const Duration(milliseconds: 1));
      }

      expect(h.sub.read().isLoading, isFalse);
      expect(h.sub.read().loadError, isNull);
      expect(h.sub.read().activeScore?.measures, hasLength(2));
      expect(h.sub.read().activeSection?.startMeasureIndex, 0);
      expect(h.sub.read().activeSection?.endMeasureIndex, 1);
    },
  );

  testWidgets(
    'waits for 500ms green match hold before opening coach result and resets progress cleanly',
    (tester) async {
      final midiRepo = _FakeMidiRepository();
      final catalogRepo = InMemoryCatalogRepository();
      final fileStore = InMemoryScoreFileStore();
      final learningRepo = InMemoryLearningRepository();
      var practiceClock = 100;
      var wallClock = 1000;
      var idCounter = 0;

      await fileStore.saveScoreBytes(
        variantId: 'v1',
        format: ScoreFormat.musicXml,
        bytes: Uint8List.fromList(
          utf8.encode(_eightMeasureXml(measureCount: 2)),
        ),
      );
      final piece = Piece(
        id: 'p_hold',
        title: 'Hold Study',
        artist: 'Tester',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        variants: <ScoreVariant>[
          ScoreVariant(
            id: 'v1',
            pieceId: 'p_hold',
            difficultyTier: DifficultyTier.beginner,
            label: 'Standard',
            fileName: 'hold.musicxml',
            storedRelativePath: 'scores/v1.musicxml',
            importedAtMs: 1,
          ),
        ],
      );
      await catalogRepo.createPiece(piece);

      final container = ProviderContainer(
        overrides: [
          midiRepositoryProvider.overrideWithValue(midiRepo),
          catalogRepositoryProvider.overrideWithValue(catalogRepo),
          scoreFileStoreProvider.overrideWithValue(fileStore),
          scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
          scoreSerializerProvider.overrideWithValue(
            const MusicXmlScoreSerializer(),
          ),
          learningRepositoryProvider.overrideWithValue(learningRepo),
          practiceClockMsProvider.overrideWithValue(() => practiceClock),
          learningClockMsProvider.overrideWithValue(() => wallClock++),
          learningIdGeneratorProvider.overrideWithValue(
            () => 'id_${++idCounter}',
          ),
          practiceChordWindowProvider.overrideWithValue(
            const Duration(milliseconds: 20),
          ),
        ],
      );
      final key = LearningSessionKey(piece: piece, routeId: 9);
      final sub = container.listen(
        learningSessionControllerProvider(key),
        (_, _) {},
      );
      addTearDown(() async {
        sub.close();
        container.dispose();
        await midiRepo.dispose();
        await catalogRepo.close();
        await learningRepo.close();
      });

      for (var i = 0; i < 6; i += 1) {
        await tester.pump(const Duration(milliseconds: 1));
      }
      final ctrl = container.read(
        learningSessionControllerProvider(key).notifier,
      );

      // Slice 0: match and wait 500ms hold.
      practiceClock = 200;
      midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(60);
      await tester.pump(const Duration(milliseconds: 500));

      // Slice 1 (final): match -> coach must NOT fire during the 500ms green hold!
      practiceClock = 900;
      midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 25));
      midiRepo.emitNoteOff(60);
      await tester.pump();
      expect(sub.read().pendingCoachResult, isNull);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 1));
      expect(
        sub.read().pendingCoachResult?.actionKind,
        CoachActionKind.repeatForMastery,
      );

      // Reset progress clears mastery & returns cleanly to stage 0.
      await ctrl.resetProgress();
      await tester.pump(const Duration(milliseconds: 1));
      expect(sub.read().pendingCoachResult, isNull);
      expect(sub.read().snapshot?.masteryByKey, isEmpty);
      expect(sub.read().activeStage?.orderIndex, 0);
    },
  );

  testWidgets(
    'preserves active handOverride when coach advances Pass 2 on the same stage',
    (tester) async {
      final h = await _setupHarness(tester);
      final fullBothStage = h.sub.read().stages.firstWhere(
        (s) =>
            s.voiceMode == LearningVoiceMode.full &&
            s.handScope == LearningHandScope.both,
      );
      await h.controller.selectStage(fullBothStage);
      await h.controller.setHandScope(LearningHandScope.right);
      expect(h.sub.read().activeHandScope, LearningHandScope.right);
      expect(h.sub.read().snapshot?.plan.handOverride, LearningHandScope.right);

      for (var i = 0; i < 4; i += 1) {
        h.setPracticeClock(200 + i * 200);
        h.midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(60);
        await tester.pump();
      }
      await tester.pump();
      expect(
        h.sub.read().pendingCoachResult?.actionKind,
        CoachActionKind.repeatForMastery,
      );

      await h.controller.applyCoachRecommendation();
      await tester.pump();

      expect(h.sub.read().activeStage?.stageKey, fullBothStage.stageKey);
      expect(h.sub.read().activeHandScope, LearningHandScope.right);
      expect(h.sub.read().snapshot?.plan.handOverride, LearningHandScope.right);
    },
  );

  testWidgets(
    'custom loop retains Pass 1 streak, reaches mastery on Pass 2, and advances to unmastered section 0',
    (tester) async {
      final h = await _setupHarness(tester);
      await h.controller.setCustomMeasureBounds(4, 5);
      expect(h.sub.read().activeSection?.sectionKey, 'c_4_5');

      // Pass 1 clean (2x D4 = 62).
      for (var i = 0; i < 2; i += 1) {
        h.setPracticeClock(200 + i * 200);
        h.midiRepo.emitNoteOn(62);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(62);
        await tester.pump();
      }
      await tester.pump();
      expect(
        h.sub.read().pendingCoachResult?.actionKind,
        CoachActionKind.repeatForMastery,
      );
      await h.controller.applyCoachRecommendation();
      await tester.pump();

      // Pass 2 clean -> mastery reached & advances to unmastered section 0 ('p_0_3').
      for (var i = 0; i < 2; i += 1) {
        h.setPracticeClock(1000 + i * 200);
        h.midiRepo.emitNoteOn(62);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(62);
        await tester.pump();
      }
      await tester.pump();

      final coach = h.sub.read().pendingCoachResult;
      expect(coach?.sectionJustMastered, isTrue);
      expect(coach?.actionKind, CoachActionKind.advanceToNextSection);
      expect(coach?.targetSection.sectionKey, 'p_0_3');
    },
  );

  testWidgets(
    'aborting 500ms green hold via restart, stepPrevious, seekToSlice, or HandMode switch does not trigger coach; restart on slice 0 resets wrong-note telemetry',
    (tester) async {
      final h = await _setupHarness(
        tester,
        measureCount: 2,
        holdDuration: const Duration(milliseconds: 500),
      );
      final practiceKey = h.sub.read().practiceKey!;
      final practiceCtrl = h.container.read(
        piecePracticeControllerProvider(practiceKey).notifier,
      );

      // Wrong note on slice 0 then Restart -> telemetry & UI counts must reset even at slice 0!
      h.setPracticeClock(200);
      h.midiRepo.emitNoteOn(61);
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(61);
      await tester.pump();
      expect(h.sub.read().wrongNotesCount, 1);

      practiceCtrl.restart();
      await tester.pump();
      expect(h.sub.read().wrongNotesCount, 0);
      expect(h.sub.read().stallsCount, 0);

      Future<void> reachFinalHold(int baseClock) async {
        h.setPracticeClock(baseClock);
        h.midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(60);
        await tester.pump(const Duration(milliseconds: 500));

        h.setPracticeClock(baseClock + 700);
        h.midiRepo.emitNoteOn(60);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(60);
        await tester.pump();
        expect(
          h.container
              .read(piecePracticeControllerProvider(practiceKey))
              .isShowingCorrect,
          isTrue,
        );
      }

      // 1) Abort final green hold via restart().
      await reachFinalHold(500);
      practiceCtrl.restart();
      await tester.pump(const Duration(milliseconds: 600));
      expect(h.sub.read().pendingCoachResult, isNull);

      // 2) Abort final green hold via stepPrevious().
      await reachFinalHold(2000);
      practiceCtrl.stepPrevious();
      await tester.pump(const Duration(milliseconds: 600));
      expect(h.sub.read().pendingCoachResult, isNull);

      // 3) Abort final green hold via seekToSlice(0).
      h.setPracticeClock(3400);
      h.midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(60);
      await tester.pump(const Duration(milliseconds: 500));
      h.setPracticeClock(4000);
      h.midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 25));
      h.midiRepo.emitNoteOff(60);
      await tester.pump();
      practiceCtrl.seekToSlice(0);
      await tester.pump(const Duration(milliseconds: 600));
      expect(h.sub.read().pendingCoachResult, isNull);

      // 4) Abort final green hold via HandMode switch.
      await reachFinalHold(5000);
      h.container
          .read(practiceHandModeProvider.notifier)
          .setMode(HandMode.left);
      await tester.pump(const Duration(milliseconds: 600));
      expect(h.sub.read().pendingCoachResult, isNull);
    },
  );

  testWidgets(
    'startOrResumePiece uses weakStartMeasureIndex/weakEndMeasureIndex to reanchor stale activeSectionKey, and storage failures surface as loadError',
    (tester) async {
      final repo = _FaultyLearningRepo();
      await repo.upsertPlan(
        const LearningPlan(
          id: 'plan-1',
          pieceId: 'p1',
          activeVariantId: 'v1',
          activeStageKey: 'v:v1|k:original|v:melodyOnly|h:right',
          activeSectionKey: 'stale_deleted_section',
          weakStartMeasureIndex: 4,
          weakEndMeasureIndex: 5,
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      );

      final h = await _setupHarness(tester, customLearningRepo: repo);
      expect(h.sub.read().snapshot?.plan.activeSectionKey, 'p_4_7');
      final resumed = await h.container
          .read(learningPlansProvider.notifier)
          .startOrResumePiece(h.piece, <String, Score>{
            'v1': h.sub.read().activeScore!,
          });
      expect(resumed?.plan.activeSectionKey, 'p_4_7');

      // Persistence failure inside _completeCurrentRun surfaces loadError without crashing.
      repo.failRecordMastery = true;
      for (var i = 0; i < 4; i += 1) {
        h.setPracticeClock(200 + i * 200);
        h.midiRepo.emitNoteOn(62);
        await tester.pump(const Duration(milliseconds: 25));
        h.midiRepo.emitNoteOff(62);
        await tester.pump();
      }
      await tester.pump();
      expect(h.sub.read().loadError, isA<LearningStorageException>());
      expect(h.sub.read().pendingCoachResult, isNull);

      // Persistence failure inside _transition surfaces loadError cleanly too.
      repo.failRecordMastery = false;
      repo.failUpsertPlan = true;
      await h.controller.selectStage(h.sub.read().stages.last);
      expect(h.sub.read().loadError, isA<LearningStorageException>());
    },
  );
}

final class _FaultyLearningRepo implements LearningRepository {
  final InMemoryLearningRepository _inner = InMemoryLearningRepository();
  bool failRecordMastery = false;
  bool failUpsertPlan = false;

  @override
  Future<List<LearningPlanSnapshot>> listPlans() => _inner.listPlans();

  @override
  Future<LearningPlanSnapshot?> getPlanForPiece(String pieceId) =>
      _inner.getPlanForPiece(pieceId);

  @override
  Future<LearningPlan> upsertPlan(LearningPlan plan) async {
    if (failUpsertPlan) {
      throw const LearningStorageException('Simulated plan write failure');
    }
    return _inner.upsertPlan(plan);
  }

  @override
  Future<void> recordMastery(SectionMasteryRecord record) async {
    if (failRecordMastery) {
      throw const LearningStorageException('Simulated mastery write failure');
    }
    return _inner.recordMastery(record);
  }

  @override
  Future<void> logMistakeEvents(List<PracticeMistakeEvent> events) =>
      _inner.logMistakeEvents(events);

  @override
  Future<List<PracticeMistakeEvent>> listMistakeEvents({
    String? pieceId,
    int limit = 100,
  }) => _inner.listMistakeEvents(pieceId: pieceId, limit: limit);

  @override
  Future<void> resetPieceProgress(String pieceId) =>
      _inner.resetPieceProgress(pieceId);

  @override
  Future<void> deletePlanForPiece(String pieceId) =>
      _inner.deletePlanForPiece(pieceId);

  @override
  Future<void> close() => _inner.close();
}
