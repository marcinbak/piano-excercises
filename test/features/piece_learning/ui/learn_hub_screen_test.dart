import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/app/theme/app_theme.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/piece_learning.dart';
import 'package:piano_exercises/shared/music/music.dart';

final class _SlowCatalogRepo extends Fake implements CatalogRepository {
  Completer<List<Piece>> nextFetch = Completer<List<Piece>>();

  @override
  Future<List<Piece>> queryPieces([
    CatalogQuery query = const CatalogQuery(),
  ]) => nextFetch.future;

  @override
  Future<void> close() async {}
}

final class _FailingLearningRepo extends Fake implements LearningRepository {
  bool shouldFail = true;

  @override
  Future<List<LearningPlanSnapshot>> listPlans() async {
    if (shouldFail) {
      throw const LearningStorageException('Simulated SQLite read failure');
    }
    return const <LearningPlanSnapshot>[];
  }

  @override
  Future<void> close() async {}
}

Piece _piece(String id, String title) {
  return Piece(
    id: id,
    title: title,
    artist: 'Beethoven',
    scale: Scale.fromKeySignature(KeySignature.cMajor),
    variants: <ScoreVariant>[
      ScoreVariant(
        id: 'v_$id',
        pieceId: id,
        difficultyTier: DifficultyTier.beginner,
        label: 'Easy',
        fileName: '$id.musicxml',
        storedRelativePath: 'scores/$id.musicxml',
        importedAtMs: 1,
      ),
    ],
  );
}

void main() {
  testWidgets(
    'LearnHubScreen shows single-CTA Import Score when Library and Learn are both empty',
    (tester) async {
      final catalogRepo = InMemoryCatalogRepository();
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await catalogRepo.close();
        await learningRepo.close();
      });
      var openedLibrary = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogRepositoryProvider.overrideWithValue(catalogRepo),
            learningRepositoryProvider.overrideWithValue(learningRepo),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: LearnHubScreen(
              onOpenPieceLearning: (_) {},
              onOpenLibrary: () => openedLibrary = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-empty-state')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('learn-empty-import-button')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-empty-import-button')),
      );
      expect(openedLibrary, isTrue);
    },
  );

  testWidgets(
    'LearnHubScreen opens LearnPiecePickerSheet when Library has pieces and resumes active Continue Learning hero card',
    (tester) async {
      final catalogRepo = InMemoryCatalogRepository();
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await catalogRepo.close();
        await learningRepo.close();
      });

      final piece = _piece('p1', 'Ode to Joy');
      await catalogRepo.createPiece(piece);

      Piece? openedPiece;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogRepositoryProvider.overrideWithValue(catalogRepo),
            learningRepositoryProvider.overrideWithValue(learningRepo),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: LearnHubScreen(
              onOpenPieceLearning: (p) => openedPiece = p,
              onOpenLibrary: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-empty-choose-button')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-empty-choose-button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-picker-piece-p1')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-picker-piece-p1')),
      );
      await tester.pumpAndSettle();
      expect(openedPiece?.id, 'p1');

      // Seed active plan with weak spot and verify Continue Learning hero card renders.
      await learningRepo.upsertPlan(
        const LearningPlan(
          id: 'plan-1',
          pieceId: 'p1',
          activeVariantId: 'v_p1',
          activeStageKey: 'v:v_p1|k:original|v:full|h:both',
          activeSectionKey: 'p_4_7',
          weakStartMeasureIndex: 4,
          weakEndMeasureIndex: 7,
          weakSectionKey: 'p_4_7',
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(LearnHubScreen)),
      );
      await container.read(learningPlansProvider.notifier).refresh();
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-continue-card')),
        findsOneWidget,
      );
      expect(find.text('Ode to Joy'), findsWidgets);
      expect(find.text('Practice Bars 5–8'), findsWidgets);
      expect(
        find.byKey(const ValueKey<String>('learn-add-piece-button')),
        findsOneWidget,
      );

      openedPiece = null;
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-continue-button')),
      );
      expect(openedPiece?.id, 'p1');
    },
  );

  testWidgets(
    'LearnHubScreen handles missing Library piece and storage errors gracefully',
    (tester) async {
      final catalogRepo = InMemoryCatalogRepository();
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await catalogRepo.close();
        await learningRepo.close();
      });

      await learningRepo.upsertPlan(
        const LearningPlan(
          id: 'plan-ghost',
          pieceId: 'missing-piece',
          activeVariantId: 'v1',
          activeStageKey: 's1',
          activeSectionKey: 'p_0_3',
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogRepositoryProvider.overrideWithValue(catalogRepo),
            learningRepositoryProvider.overrideWithValue(learningRepo),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: LearnHubScreen(
              onOpenPieceLearning: (_) {},
              onOpenLibrary: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-missing-card-missing-piece')),
        findsWidgets,
      );
      await tester.tap(
        find
            .byKey(const ValueKey<String>('learn-remove-missing-missing-piece'))
            .first,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('learn-empty-state')),
        findsOneWidget,
      );
    },
  );

  testWidgets('LearnHubScreen shows status.error view and recovers on Retry', (
    tester,
  ) async {
    final catalogRepo = InMemoryCatalogRepository();
    final failingRepo = _FailingLearningRepo();
    addTearDown(catalogRepo.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          catalogRepositoryProvider.overrideWithValue(catalogRepo),
          learningRepositoryProvider.overrideWithValue(failingRepo),
        ],
        child: MaterialApp(
          theme: buildMidnightConservatoryDarkTheme(),
          home: LearnHubScreen(
            onOpenPieceLearning: (_) {},
            onOpenLibrary: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('learn-error-state')),
      findsOneWidget,
    );
    failingRepo.shouldFail = false;
    await tester.tap(
      find.byKey(const ValueKey<String>('learn-error-retry-button')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey<String>('learn-empty-state')),
      findsOneWidget,
    );
  });

  testWidgets(
    'LearnHubScreen does not flash MissingLearnedPieceCard while catalog pieces are loading or errored with existing plans',
    (tester) async {
      final slowCatalog = _SlowCatalogRepo();
      final learningRepo = InMemoryLearningRepository();
      addTearDown(() async {
        await slowCatalog.close();
        await learningRepo.close();
      });

      await learningRepo.upsertPlan(
        const LearningPlan(
          id: 'plan-1',
          pieceId: 'p1',
          activeVariantId: 'v_p1',
          activeStageKey: 'v:v_p1|k:original|v:full|h:both',
          activeSectionKey: 'p_0_3',
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            catalogRepositoryProvider.overrideWithValue(slowCatalog),
            learningRepositoryProvider.overrideWithValue(learningRepo),
          ],
          child: MaterialApp(
            theme: buildMidnightConservatoryDarkTheme(),
            home: LearnHubScreen(
              onOpenPieceLearning: (_) {},
              onOpenLibrary: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(
        find.byKey(const ValueKey<String>('learn-loading-skeleton')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('learn-missing-card-p1')),
        findsNothing,
      );

      slowCatalog.nextFetch.completeError(
        const LearningStorageException('Catalog load failed'),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-error-state')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('learn-missing-card-p1')),
        findsNothing,
      );

      slowCatalog.nextFetch = Completer<List<Piece>>()
        ..complete(<Piece>[_piece('p1', 'Ode to Joy')]);
      await tester.tap(
        find.byKey(const ValueKey<String>('learn-error-retry-button')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('learn-continue-card')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('learn-missing-card-p1')),
        findsNothing,
      );
    },
  );
}
