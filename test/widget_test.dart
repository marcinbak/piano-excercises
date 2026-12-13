import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/app.dart';
import 'package:piano_exercises/app/app_navigation_shell.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/drill/drill.dart';
import 'package:piano_exercises/features/midi/midi.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/features/progression/progression.dart';
import 'package:piano_exercises/features/score_editor/score_editor.dart';
import 'package:piano_exercises/shared/music/music.dart';

class _StubMidiRepository implements MidiRepository {
  final StreamController<List<MidiDeviceInfo>> _devicesController =
      StreamController<List<MidiDeviceInfo>>.broadcast();
  final StreamController<MidiNoteEvent> _noteEventsController =
      StreamController<MidiNoteEvent>.broadcast();
  final StreamController<MidiBluetoothStatus> _bluetoothController =
      StreamController<MidiBluetoothStatus>.broadcast();

  void emitNoteOn(int noteNumber) {
    _noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: noteNumber,
        velocity: 96,
        isNoteOn: true,
        channel: 0,
        deviceId: 'ble-1',
        timestampMs: 0,
      ),
    );
  }

  void emitNoteOff(int noteNumber) {
    _noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: noteNumber,
        velocity: 0,
        isNoteOn: false,
        channel: 0,
        deviceId: 'ble-1',
        timestampMs: 0,
      ),
    );
  }

  @override
  Stream<List<MidiDeviceInfo>> get devicesStream => _devicesController.stream;

  @override
  Stream<MidiNoteEvent> get noteEventsStream => _noteEventsController.stream;

  @override
  Stream<MidiBluetoothStatus> get bluetoothStateStream =>
      _bluetoothController.stream;

  @override
  MidiBluetoothStatus get currentBluetoothStatus => MidiBluetoothStatus.unknown;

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
    await _devicesController.close();
    await _noteEventsController.close();
    await _bluetoothController.close();
  }
}

void main() {
  testWidgets(
    'AppNavigationShell switches Drill <-> Catalog, shares midi-status-button, and enforces DrillController pause matrix',
    (tester) async {
      final midiRepo = _StubMidiRepository();
      final catalogRepo = InMemoryCatalogRepository();
      final fileStore = InMemoryScoreFileStore();
      addTearDown(() async {
        await midiRepo.dispose();
        await catalogRepo.close();
      });

      final sampleBytes = Uint8List.fromList(
        File('test/fixtures/simplified_melody_bass.musicxml').readAsBytesSync(),
      );
      await fileStore.saveScoreBytes(
        variantId: 'v1',
        format: ScoreFormat.musicXml,
        bytes: sampleBytes,
      );
      await catalogRepo.createPiece(
        Piece(
          id: 'p1',
          title: 'Simple Waltz',
          artist: 'Bach',
          scale: Scale.fromKeySignature(const KeySignature(1)),
          variants: <ScoreVariant>[
            ScoreVariant(
              id: 'v1',
              pieceId: 'p1',
              difficultyTier: DifficultyTier.beginner,
              label: 'Easy',
              fileName: 'simplified_melody_bass.musicxml',
              storedRelativePath: 'scores/v1.musicxml',
              importedAtMs: 1,
            ),
          ],
        ),
      );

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
            scoreEditorChordWindowProvider.overrideWithValue(
              const Duration(milliseconds: 10),
            ),
            drillRandomIntProvider.overrideWithValue((_) => 0),
          ],
          child: const PianoExercisesApp(),
        ),
      );
      await tester.pumpAndSettle();

      final shellContext = tester.element(find.byType(AppNavigationShell));
      final container = ProviderScope.containerOf(shellContext);

      // Default tab is Drills Hub; DrillController starts paused until a session opens.
      expect(
        find.byKey(const ValueKey<String>('drills-hub-list')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('drills-continue-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('midi-status-button')),
        findsOneWidget,
      );
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      // Switch Drills -> Learn: DrillController & Compose stay paused; picker opens GuidedPracticeScreen.
      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_learn')));
      await tester.pumpAndSettle();
      expect(find.byType(LearnHubScreen), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab)
                  .notifier,
            )
            .isPaused,
        isTrue,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-empty-choose-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-picker-piece-p1')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(GuidedPracticeScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Switch Learn -> Library: DrillController stays paused and ignores MIDI notes.
      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_catalog')));
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('midi-status-button')),
        findsOneWidget,
      );
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      midiRepo.emitNoteOn(61);
      await tester.pump(const Duration(milliseconds: 40));
      midiRepo.emitNoteOff(61);
      await tester.pump();
      expect(container.read(drillControllerProvider).lastResult, isNull);

      // Open MidiConnectionScreen from Catalog and pop back -> Drill stays paused!
      await tester.tap(
        find.byKey(const ValueKey<String>('midi-status-button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('BLE-MIDI Connection'), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsWidgets);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      // Open PieceScoreScreen from Library -> Drill stays paused during & after pop.
      await tester.tap(find.byKey(const ValueKey<String>('open_variant_v1')));
      await tester.pumpAndSettle();
      expect(find.byType(PieceScoreScreen), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Library'), findsWidgets);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      // Switch Catalog -> Compose: Drill paused, Compose unpaused & receives MIDI notes.
      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_learn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LearnHubScreen), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_compose')));
      await tester.pumpAndSettle();
      expect(find.byType(ScoreEditorScreen), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab)
                  .notifier,
            )
            .isPaused,
        isFalse,
      );

      midiRepo.emitNoteOn(62);
      await tester.pump(const Duration(milliseconds: 30));
      midiRepo.emitNoteOff(62);
      await tester.pump();
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab),
            )
            .draft
            .measures[0]
            .notes,
        hasLength(1),
      );

      // Open MidiConnectionScreen from Compose -> Compose pauses while open, resumes on pop.
      await tester.tap(
        find.byKey(const ValueKey<String>('midi-status-button')),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab)
                  .notifier,
            )
            .isPaused,
        isTrue,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab)
                  .notifier,
            )
            .isPaused,
        isFalse,
      );

      // Switch Compose -> Drills Hub: Compose pauses & retains draft; Drill stays paused on hub.
      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_drill')));
      await tester.pumpAndSettle();
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab)
                  .notifier,
            )
            .isPaused,
        isTrue,
      );
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);
      expect(
        container
            .read(
              scoreEditorControllerProvider(ScoreEditorSessionId.composeTab),
            )
            .draft
            .measures[0]
            .notes,
        hasLength(1),
      );

      // Launch active DrillScreen from hub -> Drill unpauses and grades MIDI notes, re-pauses on pop.
      await tester.tap(
        find.byKey(const ValueKey<String>('drills-continue-button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DrillScreen), findsOneWidget);
      expect(
        container.read(drillControllerProvider.notifier).isPaused,
        isFalse,
      );

      midiRepo.emitNoteOn(60);
      await tester.pump(const Duration(milliseconds: 40));
      midiRepo.emitNoteOff(60);
      await tester.pump();
      expect(
        container.read(drillControllerProvider).lastResult?.status,
        DrillFeedbackStatus.correct,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      // Catalog -> Edit variant round-trip and PieceScoreScreen -> Edit variant round-trip.
      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_catalog')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('variant-edit-button-v1')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ScoreEditorScreen), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('editor-open-save-button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('save-title-field')),
        'Edited Waltz',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('save-submit-button')),
      );
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Edited Waltz'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey<String>('open_variant_v1')));
      await tester.pumpAndSettle();
      expect(find.byType(PieceScoreScreen), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey<String>('piece-score-edit-button')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ScoreEditorScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(PieceScoreScreen), findsOneWidget);
    },
  );

  testWidgets(
    'AppNavigationShell renders NavigationRail cleanly at 800x360 @ 1.6x with zero overflow across tabs',
    (tester) async {
      final midiRepo = _StubMidiRepository();
      addTearDown(midiRepo.dispose);
      tester.view.physicalSize = const Size(800, 360);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [midiRepositoryProvider.overrideWithValue(midiRepo)],
          child: const PianoExercisesApp(
            home: AppNavigationShell(initialTab: AppShellTab.catalog),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppNavigationShell)),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.text('Library'), findsWidgets);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_learn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(LearnHubScreen), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_compose')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(ScoreEditorScreen), findsOneWidget);
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);

      await tester.tap(find.byKey(const ValueKey<String>('shell_nav_drill')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('drills-hub-list')),
        findsOneWidget,
      );
      expect(container.read(drillControllerProvider.notifier).isPaused, isTrue);
    },
  );

  test('bootstrapPianoExercisesRoot passes created repository and falls back to in-memory on init failure', () async {
    final provided = InMemoryProgressionRepository();
    final normalRoot = await bootstrapPianoExercisesRoot(
      createProgressionRepository: () async => provided,
    );
    expect(normalRoot.progressionRepository, same(provided));

    final fallbackRoot = await bootstrapPianoExercisesRoot(
      createProgressionRepository: () async {
        throw StateError('Simulated storage plugin failure');
      },
      createLearningRepository: () async {
        throw StateError('Simulated learning DB failure');
      },
    );
    expect(
      fallbackRoot.progressionRepository,
      isA<InMemoryProgressionRepository>(),
    );
    expect(fallbackRoot.learningRepository, isA<InMemoryLearningRepository>());
  });

  test('bootstrapPianoExercisesRoot skips purgeOrphans when catalog repository falls back', () async {
    final spyStore = _SpyScoreFileStore();
    final rootOnFailure = await bootstrapPianoExercisesRoot(
      createProgressionRepository: () async => InMemoryProgressionRepository(),
      createCatalogRepository: () async {
        throw StateError('Simulated SQLite failure');
      },
      createScoreFileStore: () async => spyStore,
    );
    expect(rootOnFailure.catalogRepository, isA<InMemoryCatalogRepository>());
    expect(spyStore.purgeOrphansCalls, 0);

    final repo = InMemoryCatalogRepository();
    addTearDown(repo.close);
    await repo.createPiece(
      Piece(
        id: 'p1',
        title: 'Sonata',
        artist: 'Mozart',
        scale: Scale.fromKeySignature(KeySignature.cMajor),
        variants: <ScoreVariant>[
          ScoreVariant(
            id: 'v1',
            pieceId: 'p1',
            difficultyTier: DifficultyTier.beginner,
            label: 'Beginner',
            fileName: 'sonata.mxl',
            storedRelativePath: 'scores/v1.mxl',
            importedAtMs: 1,
          ),
        ],
      ),
    );
    await bootstrapPianoExercisesRoot(
      createProgressionRepository: () async => InMemoryProgressionRepository(),
      createCatalogRepository: () async => repo,
      createScoreFileStore: () async => spyStore,
    );
    expect(spyStore.purgeOrphansCalls, 1);
    expect(spyStore.lastActivePaths, {'scores/v1.mxl'});
  });
}

class _SpyScoreFileStore implements ScoreFileStore {
  final InMemoryScoreFileStore _delegate = InMemoryScoreFileStore();
  int purgeOrphansCalls = 0;
  Set<String>? lastActivePaths;

  @override
  Future<void> deleteScoreFile(String storedRelativePath) =>
      _delegate.deleteScoreFile(storedRelativePath);

  @override
  Future<int> purgeOrphans(Set<String> activeRelativePaths) async {
    purgeOrphansCalls += 1;
    lastActivePaths = Set<String>.of(activeRelativePaths);
    return _delegate.purgeOrphans(activeRelativePaths);
  }

  @override
  Future<Uint8List> readScoreBytes(String storedRelativePath) =>
      _delegate.readScoreBytes(storedRelativePath);

  @override
  Future<String> saveScoreBytes({
    required String variantId,
    required ScoreFormat format,
    required Uint8List bytes,
  }) => _delegate.saveScoreBytes(
    variantId: variantId,
    format: format,
    bytes: bytes,
  );
}
