import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/midi/midi.dart';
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

final class _DelayedLookupCatalogRepository implements CatalogRepository {
  _DelayedLookupCatalogRepository(this._inner);

  final InMemoryCatalogRepository _inner;
  bool armGateOnNextAttach = false;
  Completer<void>? getPieceGate;

  @override
  Future<Piece?> getPieceById(String pieceId) async {
    final gate = getPieceGate;
    if (gate != null && !gate.isCompleted) {
      await gate.future;
    }
    return _inner.getPieceById(pieceId);
  }

  @override
  Future<List<Piece>> queryPieces([
    CatalogQuery query = const CatalogQuery(),
  ]) => _inner.queryPieces(query);

  @override
  Future<int> countPieces() => _inner.countPieces();

  @override
  Future<List<Scale>> listAvailableScales() => _inner.listAvailableScales();

  @override
  Future<Piece> createPiece(Piece piece) => _inner.createPiece(piece);

  @override
  Future<Piece> attachVariant({
    required String pieceId,
    required ScoreVariant variant,
  }) async {
    final attached = await _inner.attachVariant(
      pieceId: pieceId,
      variant: variant,
    );
    if (armGateOnNextAttach) {
      armGateOnNextAttach = false;
      getPieceGate = Completer<void>();
    }
    return attached;
  }

  @override
  Future<Piece> updateVariant(CatalogVariantUpdate update) =>
      _inner.updateVariant(update);

  @override
  Future<void> applyBatch(CatalogBatchMutation batch) =>
      _inner.applyBatch(batch);

  @override
  Future<Piece?> deleteVariant({
    required String pieceId,
    required String variantId,
  }) => _inner.deleteVariant(pieceId: pieceId, variantId: variantId);

  @override
  Future<void> deletePiece(String pieceId) => _inner.deletePiece(pieceId);

  @override
  Future<Set<String>> listStoredRelativePaths() =>
      _inner.listStoredRelativePaths();

  @override
  Future<void> close() => _inner.close();
}

Score _buildDMajorScore() {
  final dMajor = Scale.fromKeySignature(const KeySignature(2));
  return Score(
    title: 'Ode to Joy',
    artist: 'Beethoven',
    scale: dMajor,
    timeSignature: TimeSignature.common,
    measures: <ScoreMeasure>[
      ScoreMeasure(
        measureNumber: 1,
        keySignature: const KeySignature(2),
        slices: <ScoreSlice>[
          ScoreSlice(
            sliceIndex: 0,
            measureNumber: 1,
            beatOffset: const RationalBeats.zero(),
            beatDuration: RationalBeats(2, 1),
            trebleNotes: <ScoreNote>[
              ScoreNote(
                staffNote: StaffNote.validated(
                  note: DiatonicNote.d,
                  octave: 4,
                  clef: Clef.treble,
                ),
                duration: DurationValue(base: NoteBaseDuration.half),
              ),
              ScoreNote(
                staffNote: StaffNote.validated(
                  note: DiatonicNote.f,
                  octave: 4,
                  clef: Clef.treble,
                  accidental: Accidental.sharp,
                ),
                duration: DurationValue(base: NoteBaseDuration.half),
              ),
            ],
            bassNotes: <ScoreNote>[
              ScoreNote(
                staffNote: StaffNote.validated(
                  note: DiatonicNote.d,
                  octave: 3,
                  clef: Clef.bass,
                ),
                duration: DurationValue(base: NoteBaseDuration.half),
              ),
            ],
          ),
          ScoreSlice(
            sliceIndex: 1,
            measureNumber: 1,
            beatOffset: RationalBeats(2, 1),
            beatDuration: RationalBeats(2, 1),
            trebleNotes: <ScoreNote>[
              ScoreNote(
                staffNote: StaffNote.validated(
                  note: DiatonicNote.g,
                  octave: 4,
                  clef: Clef.treble,
                ),
                duration: DurationValue(base: NoteBaseDuration.half),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

void main() {
  setUpAll(_loadBravura);

  testWidgets('applies live key transposition and melody-only in Wait-Mode', (
    tester,
  ) async {
    final fakeMidi = _FakeMidiRepository();
    addTearDown(fakeMidi.dispose);
    final score = _buildDMajorScore();
    final variant = ScoreVariant(
      id: 'v-orig',
      pieceId: 'p-ode',
      difficultyTier: DifficultyTier.intermediate,
      label: 'Original',
      fileName: 'ode.musicxml',
      storedRelativePath: 'scores/v-orig.musicxml',
      importedAtMs: 1000,
    );
    final piece = Piece(
      id: 'p-ode',
      title: 'Ode to Joy',
      artist: 'Beethoven',
      scale: score.scale,
      variants: <ScoreVariant>[variant],
    );
    final clockMs = <int>[0];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          midiRepositoryProvider.overrideWithValue(fakeMidi),
          practiceChordWindowProvider.overrideWithValue(
            const Duration(milliseconds: 5),
          ),
          practiceSuccessHoldDurationProvider.overrideWithValue(
            const Duration(milliseconds: 10),
          ),
          practiceClockMsProvider.overrideWithValue(() => clockMs[0]),
        ],
        child: MaterialApp(
          home: PieceScoreScreen(
            piece: piece,
            initialVariant: variant,
            initialScore: score,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('piece-score-simplify-button')),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('simplify-key-natural')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('simplify-voice-melodyOnly')),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('simplify-apply-button')),
    );
    await tester.pumpAndSettle();

    // Transposed F#4 -> E4 (MIDI 64) alone satisfies slice 0 in melody-only mode.
    fakeMidi.noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: 64,
        velocity: 96,
        isNoteOn: true,
        channel: 0,
        deviceId: 'ble-1',
        timestampMs: 0,
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    fakeMidi.noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: 64,
        velocity: 0,
        isNoteOn: false,
        channel: 0,
        deviceId: 'ble-1',
        timestampMs: 50,
      ),
    );
    await tester.pump(const Duration(milliseconds: 10));

    // Next slice is G4 -> F4 (MIDI 65); playing it completes the 2-slice piece.
    clockMs[0] = 100;
    fakeMidi.noteEventsController.add(
      MidiNoteEvent.fromChannelMessage(
        noteNumber: 65,
        velocity: 96,
        isNoteOn: true,
        channel: 0,
        deviceId: 'ble-1',
        timestampMs: 100,
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));

    expect(
      find.byKey(const ValueKey<String>('practice_completed_banner')),
      findsOneWidget,
    );
  });

  testWidgets('saves simplified score as attached catalog arrangement', (
    tester,
  ) async {
    final fakeMidi = _FakeMidiRepository();
    addTearDown(fakeMidi.dispose);
    final repo = InMemoryCatalogRepository();
    final store = InMemoryScoreFileStore();
    const serializer = MusicXmlScoreSerializer();
    final score = _buildDMajorScore();
    final storedPath = await store.saveScoreBytes(
      variantId: 'v-orig',
      format: ScoreFormat.musicXml,
      bytes: serializer.serialize(score),
    );
    final variant = ScoreVariant(
      id: 'v-orig',
      pieceId: 'p-ode',
      difficultyTier: DifficultyTier.elementary,
      label: 'Elementary',
      fileName: 'ode.musicxml',
      storedRelativePath: storedPath,
      importedAtMs: 1000,
    );
    final piece = await repo.createPiece(
      Piece(
        id: 'p-ode',
        title: 'Ode to Joy',
        artist: 'Beethoven',
        scale: score.scale,
        variants: <ScoreVariant>[variant],
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          midiRepositoryProvider.overrideWithValue(fakeMidi),
          catalogRepositoryProvider.overrideWithValue(repo),
          scoreFileStoreProvider.overrideWithValue(store),
          scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
          scoreSerializerProvider.overrideWithValue(
            const MusicXmlScoreSerializer(),
          ),
        ],
        child: MaterialApp(
          home: PieceScoreScreen(piece: piece, initialVariant: variant),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('piece-score-simplify-button')),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey<String>('simplify-key-natural')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('simplify-voice-outline')),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey<String>('simplify-save-variant-button')),
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('simplify-save-variant-button')),
    );
    await tester.pumpAndSettle();

    final updated = await repo.getPieceById(piece.id);
    expect(updated, isNotNull);
    expect(updated!.variants.length, 2);
    final savedVariant = updated.variants.firstWhere((v) => v.id != 'v-orig');
    expect(savedVariant.difficultyTier, DifficultyTier.beginner);
    expect(savedVariant.label, 'C Major · Outline');

    final savedBytes = await store.readScoreBytes(
      savedVariant.storedRelativePath,
    );
    final parsed = const MusicXmlScoreParser().parseBytes(
      savedBytes,
      fileName: savedVariant.fileName,
    );
    expect(parsed.score.scale.keySignature, KeySignature.cMajor);
    expect(parsed.score.slices.first.trebleNotes.single.midiNote.number, 64);
    expect(parsed.score.slices.first.bassNotes.single.midiNote.number, 48);
  });

  testWidgets(
    'awaits livePieceProvider reload so newly saved variant never flashes to variants.first',
    (tester) async {
      final fakeMidi = _FakeMidiRepository();
      addTearDown(fakeMidi.dispose);
      final repo = _DelayedLookupCatalogRepository(InMemoryCatalogRepository());
      final store = InMemoryScoreFileStore();
      const serializer = MusicXmlScoreSerializer();
      final score = _buildDMajorScore();
      final pathOrig = await store.saveScoreBytes(
        variantId: 'v-orig',
        format: ScoreFormat.musicXml,
        bytes: serializer.serialize(score),
      );
      final pathAlt = await store.saveScoreBytes(
        variantId: 'v-alt',
        format: ScoreFormat.musicXml,
        bytes: serializer.serialize(score),
      );
      final variantOrig = ScoreVariant(
        id: 'v-orig',
        pieceId: 'p-ode',
        difficultyTier: DifficultyTier.advanced,
        label: 'Original',
        fileName: 'ode.musicxml',
        storedRelativePath: pathOrig,
        importedAtMs: 1000,
      );
      final variantAlt = ScoreVariant(
        id: 'v-alt',
        pieceId: 'p-ode',
        difficultyTier: DifficultyTier.intermediate,
        label: 'Intermediate',
        fileName: 'ode_alt.musicxml',
        storedRelativePath: pathAlt,
        importedAtMs: 2000,
      );
      final piece = await repo.createPiece(
        Piece(
          id: 'p-ode',
          title: 'Ode to Joy',
          artist: 'Beethoven',
          scale: score.scale,
          variants: <ScoreVariant>[variantOrig, variantAlt],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            midiRepositoryProvider.overrideWithValue(fakeMidi),
            catalogRepositoryProvider.overrideWithValue(repo),
            scoreFileStoreProvider.overrideWithValue(store),
            scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
            scoreSerializerProvider.overrideWithValue(
              const MusicXmlScoreSerializer(),
            ),
          ],
          child: MaterialApp(
            home: PieceScoreScreen(piece: piece, initialVariant: variantAlt),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('piece-score-simplify-button')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('simplify-key-natural')),
      );
      await tester.pumpAndSettle();

      repo.armGateOnNextAttach = true;
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('simplify-save-variant-button')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('simplify-save-variant-button')),
      );

      for (var i = 0; i < 6; i += 1) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(repo.getPieceGate, isNotNull);
      expect(repo.getPieceGate!.isCompleted, isFalse);
      final midReloadOrigChip = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey<String>('variant_chip_v-orig')),
      );
      final midReloadAltChip = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey<String>('variant_chip_v-alt')),
      );
      expect(midReloadOrigChip.selected, isFalse);
      expect(midReloadAltChip.selected, isTrue);

      repo.getPieceGate!.complete();
      repo.getPieceGate = null;
      await tester.pumpAndSettle();

      final updated = await repo.getPieceById(piece.id);
      expect(updated, isNotNull);
      expect(updated!.variants.length, 3);
      final savedVariant = updated.variants.firstWhere(
        (v) => v.id != 'v-orig' && v.id != 'v-alt',
      );
      final savedChip = tester.widget<ChoiceChip>(
        find.byKey(ValueKey<String>('variant_chip_${savedVariant.id}')),
      );
      expect(savedChip.selected, isTrue);
    },
  );

  testWidgets(
    'handles livePieceProvider reload exception or route pop mid-reload cleanly',
    (tester) async {
      final fakeMidi = _FakeMidiRepository();
      addTearDown(fakeMidi.dispose);
      final repo = _DelayedLookupCatalogRepository(InMemoryCatalogRepository());
      final store = InMemoryScoreFileStore();
      const serializer = MusicXmlScoreSerializer();
      final score = _buildDMajorScore();
      final pathOrig = await store.saveScoreBytes(
        variantId: 'v-orig',
        format: ScoreFormat.musicXml,
        bytes: serializer.serialize(score),
      );
      final variantOrig = ScoreVariant(
        id: 'v-orig',
        pieceId: 'p-ode',
        difficultyTier: DifficultyTier.intermediate,
        label: 'Original',
        fileName: 'ode.musicxml',
        storedRelativePath: pathOrig,
        importedAtMs: 1000,
      );
      final piece = await repo.createPiece(
        Piece(
          id: 'p-ode',
          title: 'Ode to Joy',
          artist: 'Beethoven',
          scale: score.scale,
          variants: <ScoreVariant>[variantOrig],
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            midiRepositoryProvider.overrideWithValue(fakeMidi),
            catalogRepositoryProvider.overrideWithValue(repo),
            scoreFileStoreProvider.overrideWithValue(store),
            scoreParserProvider.overrideWithValue(const MusicXmlScoreParser()),
            scoreSerializerProvider.overrideWithValue(
              const MusicXmlScoreSerializer(),
            ),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PieceScoreScreen(
                        piece: piece,
                        initialVariant: variantOrig,
                      ),
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('piece-score-simplify-button')),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey<String>('simplify-key-natural')),
      );
      await tester.pumpAndSettle();

      repo.armGateOnNextAttach = true;
      await tester.ensureVisible(
        find.byKey(const ValueKey<String>('simplify-save-variant-button')),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('simplify-save-variant-button')),
      );

      for (var i = 0; i < 6; i += 1) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(repo.getPieceGate, isNotNull);

      // Pop PieceScoreScreen mid-reload so autoDispose livePieceProvider disposes.
      Navigator.of(tester.element(find.byType(PieceScoreScreen))).pop();
      await tester.pumpAndSettle();

      repo.getPieceGate!.completeError(StateError('Provider disposed'));
      repo.getPieceGate = null;
      await tester.pumpAndSettle();

      expect(find.text('Open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
