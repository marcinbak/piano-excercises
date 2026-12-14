import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/shared/music/music.dart';

Piece _makePiece({
  required String id,
  required String title,
  required String artist,
  required Scale scale,
  required String fileName,
}) {
  return Piece(
    id: id,
    title: title,
    artist: artist,
    scale: scale,
    variants: <ScoreVariant>[
      ScoreVariant(
        id: 'v_$id',
        pieceId: id,
        difficultyTier: DifficultyTier.beginner,
        label: 'Beginner',
        fileName: fileName,
        storedRelativePath: 'scores/$fileName',
        importedAtMs: 1,
      ),
    ],
  );
}

void main() {
  final ode = _makePiece(
    id: 'p_ode',
    title: 'Ode to Joy',
    artist: 'Ludwig van Beethoven',
    scale: Scale.fromKeySignature(KeySignature.cMajor),
    fileName: 'ode_joy_easy.mxl',
  );
  final furElise = _makePiece(
    id: 'p_fur',
    title: 'Für Elise',
    artist: 'Ludwig van Beethoven',
    scale: Scale.fromKeySignature(const KeySignature(0), mode: ScaleMode.minor),
    fileName: 'bagatelle_woo59.musicxml',
  );
  final minuet = _makePiece(
    id: 'p_minuet',
    title: 'Minuet in G',
    artist: 'Christian Petzold',
    scale: Scale.fromKeySignature(const KeySignature(1)),
    fileName: 'bwv_anh_114.mxl',
  );

  Widget buildHost(List<Piece> pieces, ValueChanged<Piece?> onPicked) {
    return ProviderScope(
      overrides: [
        unfilteredCatalogPiecesProvider.overrideWith((_) async => pieces),
      ],
      child: MaterialApp(
        theme: buildMidnightConservatoryDarkTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  final picked = await LearnPiecePickerSheet.show(context);
                  onPicked(picked);
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'LearnPiecePickerSheet filters by title, diacritics, composer, key, and file',
    (tester) async {
      Piece? selected;
      await tester.pumpWidget(
        buildHost(<Piece>[ode, furElise, minuet], (p) => selected = p),
      );
      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      final searchField = find.byKey(
        const ValueKey<String>('learn-picker-search-field'),
      );
      expect(searchField, findsOneWidget);
      expect(find.text('Ode to Joy'), findsOneWidget);
      expect(find.text('Für Elise'), findsOneWidget);
      expect(find.text('Minuet in G'), findsOneWidget);

      // Diacritic-folded search matches "Für Elise".
      await tester.enterText(searchField, 'fur');
      await tester.pumpAndSettle();
      expect(find.text('Für Elise'), findsOneWidget);
      expect(find.text('Ode to Joy'), findsNothing);
      expect(find.text('Minuet in G'), findsNothing);

      // Filename search matches "Minuet in G".
      await tester.enterText(searchField, 'bwv');
      await tester.pumpAndSettle();
      expect(find.text('Minuet in G'), findsOneWidget);
      expect(find.text('Für Elise'), findsNothing);

      // Clear button restores full list.
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-picker-search-clear')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ode to Joy'), findsOneWidget);
      expect(find.text('Für Elise'), findsOneWidget);
      expect(find.text('Minuet in G'), findsOneWidget);

      // Picking a filtered result pops with the selected piece.
      await tester.enterText(searchField, 'petzold g major');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-picker-piece-p_minuet')),
      );
      await tester.pumpAndSettle();
      expect(selected, minuet);
    },
  );

  testWidgets('LearnPiecePickerSheet shows empty state and Clear search CTA', (
    tester,
  ) async {
    await tester.pumpWidget(buildHost(<Piece>[ode, furElise], (_) {}));
    await tester.tap(find.text('Open Picker'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey<String>('learn-picker-search-field')),
      'chopin nocturne',
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-picker-no-matches')),
      findsOneWidget,
    );
    expect(find.text('Clear search'), findsOneWidget);

    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Ode to Joy'), findsOneWidget);
    expect(find.text('Für Elise'), findsOneWidget);
  });

  testWidgets(
    'LearnPiecePickerSheet handles compact phone with open keyboard without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(375, 667);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildHost(<Piece>[ode, furElise, minuet], (_) {}),
      );
      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Ode to Joy'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey<String>('learn-picker-search-field')),
        'unmatched query text that is long enough to test clipping cleanly',
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('learn-picker-no-matches')),
        findsOneWidget,
      );
      expect(find.text('Clear search'), findsOneWidget);
    },
  );

  testWidgets(
    'LearnPiecePickerSheet handles landscape phone with open keyboard without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(667, 375);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        buildHost(<Piece>[ode, furElise, minuet], (_) {}),
      );
      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey<String>('learn-picker-search-field')),
        findsOneWidget,
      );
    },
  );
}
