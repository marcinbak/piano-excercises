import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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
  final List<int> allNotesOffChannels = <int>[];
  final List<int> noteOns = <int>[];

  @override
  Future<void> sendNoteOn(
    MidiNote note, {
    int velocity = 96,
    int channel = 0,
    String? deviceId,
  }) async {
    noteOns.add(note.number);
  }

  @override
  Future<void> sendNoteOff(
    MidiNote note, {
    int channel = 0,
    String? deviceId,
  }) async {}

  @override
  Future<void> sendAllNotesOff({int channel = 0, String? deviceId}) async {
    allNotesOffChannels.add(channel);
  }
}

class _RecordingPcmOutput implements PcmAudioOutput {
  @override
  int get sampleRate => 24000;

  int queuedChunks = 0;
  int stopCalls = 0;

  @override
  Future<void> enqueuePcm16Mono(Uint8List pcmBytes) async {
    queuedChunks += 1;
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
  }

  @override
  Future<void> dispose() async {}
}

class _DelayedPlanLearningRepo implements LearningRepository {
  final InMemoryLearningRepository _delegate = InMemoryLearningRepository();
  Completer<void>? recordMasteryGate;

  @override
  Future<List<LearningPlanSnapshot>> listPlans() => _delegate.listPlans();

  @override
  Future<LearningPlanSnapshot?> getPlanForPiece(String pieceId) =>
      _delegate.getPlanForPiece(pieceId);

  @override
  Future<LearningPlan> upsertPlan(LearningPlan plan) =>
      _delegate.upsertPlan(plan);

  @override
  Future<void> recordMastery(SectionMasteryRecord record) async {
    final gate = recordMasteryGate;
    if (gate != null && !gate.isCompleted) {
      recordMasteryGate = null;
      await gate.future;
    }
    return _delegate.recordMastery(record);
  }

  @override
  Future<void> logMistakeEvents(List<PracticeMistakeEvent> events) =>
      _delegate.logMistakeEvents(events);

  @override
  Future<List<PracticeMistakeEvent>> listMistakeEvents({
    String? pieceId,
    int limit = 100,
  }) => _delegate.listMistakeEvents(pieceId: pieceId, limit: limit);

  @override
  Future<void> resetPieceProgress(String pieceId) =>
      _delegate.resetPieceProgress(pieceId);

  @override
  Future<void> deletePlanForPiece(String pieceId) =>
      _delegate.deletePlanForPiece(pieceId);

  @override
  Future<void> close() => _delegate.close();
}

String _eightMeasureXml() {
  final measures = StringBuffer();
  for (var m = 1; m <= 8; m += 1) {
    final step = m <= 4 ? 'C' : 'D';
    measures.write('''
    <measure number="$m">
      ${m == 1 ? '<attributes><divisions>1</divisions><key><fifths>0</fifths></key><time><beats>4</beats><beat-type>4</beat-type></time><staves>2</staves><clef number="1"><sign>G</sign><line>2</line></clef><clef number="2"><sign>F</sign><line>4</line></clef></attributes><direction placement="above"><direction-type><metronome><beat-unit>quarter</beat-unit><per-minute>120</per-minute></metronome></direction-type><sound tempo="120"/></direction>' : ''}
      <note><pitch><step>$step</step><octave>4</octave></pitch><duration>4</duration><type>whole</type><voice>1</voice><staff>1</staff></note>
      <backup><duration>4</duration></backup>
      <note><pitch><step>C</step><octave>3</octave></pitch><duration>4</duration><type>whole</type><voice>2</voice><staff>2</staff></note>
    </measure>''');
  }
  return '''<?xml version="1.0" encoding="UTF-8"?>
<score-partwise version="4.0">
  <work><work-title>Tempo Study</work-title></work>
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
    _StubMidiOutputSink midiSink,
    _RecordingPcmOutput pcmOut,
    LearningRepository learningRepo,
  })
>
_setupTempoHarness(
  WidgetTester tester, {
  DifficultyTier tier = DifficultyTier.intermediate,
  List<MidiDeviceInfo>? initialDevices,
  LearningRepository? customLearningRepo,
}) async {
  final midiRepo = _FakeMidiRepository();
  if (initialDevices != null) {
    midiRepo.devices = initialDevices;
  }
  final midiSink = _StubMidiOutputSink();
  final pcmOut = _RecordingPcmOutput();
  final catalogRepo = InMemoryCatalogRepository();
  final fileStore = InMemoryScoreFileStore();
  final learningRepo = customLearningRepo ?? InMemoryLearningRepository();
  var wallClock = 1000;
  var idCounter = 0;

  await fileStore.saveScoreBytes(
    variantId: 'v1',
    format: ScoreFormat.musicXml,
    bytes: Uint8List.fromList(utf8.encode(_eightMeasureXml())),
  );
  final piece = Piece(
    id: 'p1',
    title: 'Tempo Study',
    artist: 'Tester',
    scale: Scale.fromKeySignature(KeySignature.cMajor),
    variants: <ScoreVariant>[
      ScoreVariant(
        id: 'v1',
        pieceId: 'p1',
        difficultyTier: tier,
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
      midiOutputSinkProvider.overrideWithValue(midiSink),
      pcmAudioOutputProvider.overrideWithValue(pcmOut),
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
      learningClockMsProvider.overrideWithValue(() => wallClock++),
      learningIdGeneratorProvider.overrideWithValue(() => 'id_${++idCounter}'),
      practiceChordWindowProvider.overrideWithValue(
        const Duration(milliseconds: 20),
      ),
      practiceSuccessHoldDurationProvider.overrideWithValue(Duration.zero),
    ],
  );

  final key = LearningSessionKey(piece: piece, routeId: 11);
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
    midiSink: midiSink,
    pcmOut: pcmOut,
    learningRepo: learningRepo,
  );
}

Future<void> _pumpCleanFourWholeBarRun(
  WidgetTester tester,
  _FakeMidiRepository midiRepo, {
  required int speedPercent,
  int midiNote = 60,
}) async {
  // Beat duration scales inversely with speedPercent: 500ms at 100%.
  final barMs = (2000 * 100 / speedPercent).round();
  // Count-in is 1 measure (barMs). Play on beat 1 of each of the 4 bars.
  await tester.pump(Duration(milliseconds: barMs));
  for (var bar = 0; bar < 4; bar += 1) {
    midiRepo.emitNoteOn(midiNote);
    await tester.pump(const Duration(milliseconds: 20));
    midiRepo.emitNoteOff(midiNote);
    await tester.pump(Duration(milliseconds: barMs - 20));
  }
  await tester.pump(const Duration(milliseconds: 120));
  await tester.pump();
}

void main() {
  sqfliteFfiInit();

  test('SqliteLearningRepository persists Tempo prefs, monotonic bests, and signed timingOffsetMs without schema migration', () async {
    final tempDir = Directory.systemTemp.createTempSync('learning_tempo_db_');
    final dbPath = p.join(tempDir.path, 'piece_learning.db');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    var repo = await SqliteLearningRepository.open(
      databaseFactory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    await repo.upsertPlan(
      const LearningPlan(
        id: 'plan_1',
        pieceId: 'p1',
        activeVariantId: 'v1',
        activeStageKey: 'stage_rh',
        activeSectionKey: 'sec_0',
        activeMode: LearningMode.tempo,
        tempoTolerance: TimingTolerancePreset.relaxed,
        tempoSpeedPercent: 85,
        createdAtMs: 100,
        updatedAtMs: 200,
      ),
    );
    await repo.recordMastery(
      const SectionMasteryRecord(
        planId: 'plan_1',
        variantId: 'v1',
        stageKey: 'stage_rh',
        sectionKey: 'sec_0',
        startMeasureIndex: 0,
        endMeasureIndex: 3,
        cleanPassStreak: 2,
        isMastered: true,
        bestAccuracy: 0.98,
        attemptsCount: 3,
        bestTempoSpeedPercent: 100,
        bestTimingAccuracy: 0.94,
        updatedAtMs: 200,
      ),
    );
    // Lower subsequent tempo speed/timing must keep monotonic maxima!
    await repo.recordMastery(
      const SectionMasteryRecord(
        planId: 'plan_1',
        variantId: 'v1',
        stageKey: 'stage_rh',
        sectionKey: 'sec_0',
        startMeasureIndex: 0,
        endMeasureIndex: 3,
        cleanPassStreak: 2,
        isMastered: true,
        bestAccuracy: 0.70,
        attemptsCount: 4,
        bestTempoSpeedPercent: 70,
        bestTimingAccuracy: 0.65,
        updatedAtMs: 300,
      ),
    );
    await repo.logMistakeEvents(<PracticeMistakeEvent>[
      PracticeMistakeEvent(
        id: 'm_early',
        planId: 'plan_1',
        pieceId: 'p1',
        variantId: 'v1',
        stageKey: 'stage_rh',
        sectionKey: 'sec_0',
        measureIndex: 1,
        sliceIndex: 4,
        clef: Clef.treble,
        expectedMidiNotes: const <int>[60],
        playedMidiNotes: const <int>[60],
        hesitationMs: 0,
        timingOffsetMs: -145,
        occurredAtMs: 301,
      ),
    ]);
    await repo.close();

    repo = await SqliteLearningRepository.open(
      databaseFactory: databaseFactoryFfi,
      databasePath: dbPath,
    );
    addTearDown(repo.close);

    final snapshot = await repo.getPlanForPiece('p1');
    expect(snapshot, isNotNull);
    expect(snapshot!.plan.activeMode, LearningMode.tempo);
    expect(snapshot.plan.tempoTolerance, TimingTolerancePreset.relaxed);
    expect(snapshot.plan.tempoSpeedPercent, 85);

    final mastery = snapshot.masteryFor('v1', 'stage_rh', 'sec_0');
    expect(mastery?.isMastered, isTrue);
    expect(mastery?.isTempoMastered, isTrue);
    expect(mastery?.bestTempoSpeedPercent, 100);
    expect(mastery?.bestTimingAccuracy, closeTo(0.94, 1e-6));

    final recent = await repo.listMistakeEvents(pieceId: 'p1');
    expect(recent.single.timingOffsetMs, -145);
  });

  testWidgets(
    'LearningSessionController switches Wait/Tempo, ramps 70% -> 85% -> 100%, persists signed timingOffsetMs, and offers 2-fail Wait-Mode fallback',
    (tester) async {
      final h = await _setupTempoHarness(tester);
      expect(h.sub.read().tempoTolerance, TimingTolerancePreset.standard);
      expect(h.sub.read().tempoSpeedPercent, 100);
      expect(h.sub.read().activeMode, LearningMode.wait);

      await h.controller.setLearningMode(LearningMode.tempo);
      await tester.pump();
      expect(h.sub.read().activeMode, LearningMode.tempo);
      expect(h.sub.read().tempoKey, isNotNull);
      expect(
        h.container
            .read(tempoPracticeControllerProvider(h.sub.read().tempoKey!))
            .isEnabled,
        isTrue,
      );
      expect(h.container.read(practicePlaybackPausedProvider(11)), isTrue);

      await h.controller.setTimingTolerance(TimingTolerancePreset.relaxed);
      await h.controller.setTempoSpeedPercent(70);
      await tester.pump();

      // 1st failed loop at 70%: play bar 1 late (+210ms = offBeat under relaxed ±180/±320ms), miss bars 2..4.
      final bar70Ms = (2000 * 100 / 70).round();
      await tester.pump(Duration(milliseconds: bar70Ms + 210));
      h.midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 20));
      h.midiRepo.emitNoteOff(60);
      await tester.pump(Duration(milliseconds: bar70Ms * 4));
      await tester.pump();

      final fail1 = h.sub.read().pendingCoachResult;
      expect(fail1?.tempoDetails?.consecutiveFailures, 1);
      expect(fail1?.tempoDetails?.offerWaitModeFallback, isFalse);

      // Verify signed timingOffsetMs was persisted to mistake log.
      final mistakes = await h.learningRepo.listMistakeEvents(pieceId: 'p1');
      expect(mistakes.any((m) => (m.timingOffsetMs ?? 0) > 180), isTrue);

      // Dismiss & run 2nd failed loop -> triggers Wait-Mode fallback CTA.
      await h.controller.applyCoachRecommendation();
      await tester.pump();
      await tester.pump(Duration(milliseconds: bar70Ms * 5 + 200));
      await tester.pump();

      final fail2 = h.sub.read().pendingCoachResult;
      expect(fail2?.tempoDetails?.consecutiveFailures, 2);
      expect(fail2?.tempoDetails?.offerWaitModeFallback, isTrue);
      expect(h.sub.read().showWaitModeFallback, isTrue);

      // One-tap fallback returns cleanly to Wait Mode.
      await h.controller.fallbackToWaitMode();
      await tester.pump();
      expect(h.sub.read().activeMode, LearningMode.wait);
      expect(h.sub.read().showWaitModeFallback, isFalse);
      expect(h.sub.read().consecutiveTempoFailures, 0);
      expect(
        h.container
            .read(tempoPracticeControllerProvider(h.sub.read().tempoKey!))
            .isEnabled,
        isFalse,
      );

      // Re-enable Tempo Mode at 70% and ramp 70% -> 85% -> 100%!
      await h.controller.setLearningMode(LearningMode.tempo);
      await h.controller.setTempoSpeedPercent(70);
      await tester.pump();

      await _pumpCleanFourWholeBarRun(tester, h.midiRepo, speedPercent: 70);
      expect(
        h.sub.read().pendingCoachResult?.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.rampStepUp,
      );
      expect(
        h.sub.read().pendingCoachResult?.tempoDetails?.nextSpeedPercent,
        85,
      );
      // Plan retains current 70% speed until user accepts coach recommendation (n3).
      final preAcceptPlan = await h.learningRepo.getPlanForPiece('p1');
      expect(preAcceptPlan?.plan.tempoSpeedPercent, 70);

      await h.controller.applyCoachRecommendation();
      await tester.pump();
      expect(h.sub.read().tempoSpeedPercent, 85);
      final postAcceptPlan = await h.learningRepo.getPlanForPiece('p1');
      expect(postAcceptPlan?.plan.tempoSpeedPercent, 85);

      await _pumpCleanFourWholeBarRun(tester, h.midiRepo, speedPercent: 85);
      expect(
        h.sub.read().pendingCoachResult?.tempoDetails?.nextSpeedPercent,
        100,
      );
      await h.controller.applyCoachRecommendation();
      await tester.pump();
      expect(h.sub.read().tempoSpeedPercent, 100);

      await _pumpCleanFourWholeBarRun(tester, h.midiRepo, speedPercent: 100);
      final masteredState = h.sub.read();
      expect(
        masteredState.pendingCoachResult?.tempoDetails?.tempoActionKind,
        TempoCoachActionKind.advanceToNextSection,
      );
      expect(masteredState.tempoMastered, isTrue);
    },
  );

  testWidgets(
    'LearningSessionController pauses Tempo-Mode cleanly on MIDI disconnect without false misses and restarts with count-in on reconnect',
    (tester) async {
      final h = await _setupTempoHarness(tester);
      await h.controller.setLearningMode(LearningMode.tempo);
      await tester.pump();

      // Advance past 2000ms count-in into playing state.
      await tester.pump(const Duration(milliseconds: 2000));
      final tempoKey = h.sub.read().tempoKey!;
      expect(
        h.container.read(tempoPracticeControllerProvider(tempoKey)).status,
        TempoSessionStatus.playing,
      );

      // Disconnect MIDI -> pauses without missed notes.
      h.midiRepo.emitDevices(const <MidiDeviceInfo>[]);
      await tester.pump();
      expect(h.sub.read().isMidiDisconnected, isTrue);
      expect(
        h.container.read(tempoPracticeControllerProvider(tempoKey)).status,
        TempoSessionStatus.paused,
      );

      await tester.pump(const Duration(milliseconds: 3000));
      expect(
        h.container.read(tempoPracticeControllerProvider(tempoKey)).missedCount,
        0,
      );

      // Reconnect MIDI -> restarts cleanly with 1-measure count-in.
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
      final restarted = h.container.read(
        tempoPracticeControllerProvider(tempoKey),
      );
      expect(restarted.status, TempoSessionStatus.countingIn);
      expect(restarted.countInBeatLabel, 'Count-in 1 / 4');
    },
  );

  testWidgets(
    'LearningSessionController stage/hand transitions preserve Tempo pause without double startRun (c1/n4) and drop stale async completions (s4)',
    (tester) async {
      final delayedRepo = _DelayedPlanLearningRepo();
      final h = await _setupTempoHarness(
        tester,
        customLearningRepo: delayedRepo,
      );
      await h.controller.setLearningMode(LearningMode.tempo);
      await tester.pump();

      final initialTempoKey = h.sub.read().tempoKey!;
      expect(h.container.read(practicePlaybackPausedProvider(11)), isTrue);

      // Select Stage 2 (Both Hands -> new TempoSessionKey and HandMode change).
      final nextStage = h.sub.read().stages.last;
      final noteOnsBeforeStage = h.midiSink.noteOns.length;
      await h.controller.selectStage(nextStage);
      final allOffsAtNewStart = h.midiSink.allNotesOffChannels.length;
      await tester.pump();

      final nextTempoKey = h.sub.read().tempoKey!;
      expect(nextTempoKey, isNot(initialTempoKey));
      expect(h.container.read(practicePlaybackPausedProvider(11)), isTrue);
      final nextTempoState = h.container.read(
        tempoPracticeControllerProvider(nextTempoKey),
      );
      expect(nextTempoState.isEnabled, isTrue);
      // Only a single startRun() occurred on the new controller despite hand-mode switch!
      expect(nextTempoState.runId, 1);
      expect(h.midiSink.noteOns.length, noteOnsBeforeStage + 1);
      // Old key autoDispose must not flush MIDI clicks or release Wait-Mode pause after Beat 1.
      expect(h.midiSink.allNotesOffChannels.length, allOffsAtNewStart);
      expect(h.container.read(practicePlaybackPausedProvider(11)), isTrue);

      // Stall persistCompletedTempoRun on recordMastery, switch back to Wait-Mode, then complete gate!
      final gate = Completer<void>();
      delayedRepo.recordMasteryGate = gate;
      await tester.pump(
        const Duration(milliseconds: 11000),
      ); // finishes Tempo loop
      await h.controller.setLearningMode(LearningMode.wait);
      await tester.pump();
      expect(h.sub.read().activeMode, LearningMode.wait);
      expect(h.sub.read().pendingCoachResult, isNull);

      gate.complete();
      await tester.pump();
      await tester.pump();

      // Stale Tempo completion must be discarded without overwriting the Wait-Mode plan or pausing!
      expect(h.sub.read().pendingCoachResult, isNull);
      expect(h.container.read(practiceRoutePausedProvider(11)), isFalse);
      final persisted = await h.learningRepo.getPlanForPiece('p1');
      expect(persisted?.plan.activeMode, LearningMode.wait);
      expect(persisted?.plan.weakSectionKey, isNull);
    },
  );
}
