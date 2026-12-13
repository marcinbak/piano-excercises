import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:piano_exercises/features/piece_learning/data/sqlite_learning_repository.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  group('SqliteLearningRepository', () {
    late Directory tempDir;
    late String dbPath;
    late SqliteLearningRepository repo;

    setUp(() async {
      tempDir = Directory.systemTemp.createTempSync('learning_sqlite_test_');
      dbPath = p.join(tempDir.path, 'piece_learning.db');
      repo = await SqliteLearningRepository.open(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );
    });

    tearDown(() async {
      await repo.close();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('enables PRAGMA foreign_keys across cold restart and pre-provisions Phase 2 tempo columns', () async {
      expect(await repo.debugIsForeignKeysEnabled(), isTrue);

      final rawDb = await databaseFactoryFfi.openDatabase(dbPath);
      addTearDown(rawDb.close);
      final planCols = (await rawDb.rawQuery(
        'PRAGMA table_info(learning_plans)',
      )).map((r) => r['name']).toSet();
      final masteryCols = (await rawDb.rawQuery(
        'PRAGMA table_info(section_mastery)',
      )).map((r) => r['name']).toSet();
      final mistakeCols = (await rawDb.rawQuery(
        'PRAGMA table_info(practice_mistake_events)',
      )).map((r) => r['name']).toSet();

      expect(
        planCols,
        containsAll(<String>['tempo_tolerance', 'tempo_speed_percent']),
      );
      expect(
        masteryCols,
        containsAll(<String>[
          'best_tempo_speed_percent',
          'best_timing_accuracy',
        ]),
      );
      expect(mistakeCols, contains('timing_offset_ms'));

      await repo.close();
      repo = await SqliteLearningRepository.open(
        databaseFactory: databaseFactoryFfi,
        databasePath: dbPath,
      );
      expect(await repo.debugIsForeignKeysEnabled(), isTrue);
    });

    test('upsertPlan is idempotent per piece_id without cascading child deletions and persists monotonic mastery', () async {
      final created = await repo.upsertPlan(
        const LearningPlan(
          id: 'plan-1',
          pieceId: 'piece-1',
          activeVariantId: 'v1',
          activeStageKey: 's1',
          activeSectionKey: 'p_0_3',
          createdAtMs: 100,
          updatedAtMs: 100,
        ),
      );
      await repo.recordMastery(
        SectionMasteryRecord(
          planId: created.id,
          variantId: 'v1',
          stageKey: 's1',
          sectionKey: 'p_0_3',
          startMeasureIndex: 0,
          endMeasureIndex: 3,
          cleanPassStreak: 2,
          isMastered: true,
          bestAccuracy: 0.96,
          bestStallCount: 0,
          attemptsCount: 2,
          updatedAtMs: 200,
        ),
      );
      await repo.logMistakeEvents(<PracticeMistakeEvent>[
        PracticeMistakeEvent(
          id: 'm1',
          planId: created.id,
          pieceId: 'piece-1',
          variantId: 'v1',
          stageKey: 's1',
          sectionKey: 'p_0_3',
          measureIndex: 2,
          sliceIndex: 4,
          clef: Clef.bass,
          expectedMidiNotes: const <int>[48, 52],
          playedMidiNotes: const <int>[50],
          hesitationMs: 1850,
          occurredAtMs: 250,
        ),
      ]);

      // Upsert plan with a new ID candidate for the same pieceId -> updates in-place, preserving child rows!
      final updated = await repo.upsertPlan(
        const LearningPlan(
          id: 'plan-ignored-new-id',
          pieceId: 'piece-1',
          activeVariantId: 'v1',
          activeStageKey: 's1',
          activeSectionKey: 'p_4_7',
          weakStartMeasureIndex: 4,
          weakEndMeasureIndex: 7,
          weakSectionKey: 'p_4_7',
          createdAtMs: 999,
          updatedAtMs: 300,
        ),
      );
      expect(updated.id, created.id);
      expect(updated.createdAtMs, 100);

      // Subsequent non-mastered attempt must NOT downgrade isMastered or bestAccuracy!
      await repo.recordMastery(
        const SectionMasteryRecord(
          planId: 'plan-1',
          variantId: 'v1',
          stageKey: 's1',
          sectionKey: 'p_0_3',
          startMeasureIndex: 0,
          endMeasureIndex: 3,
          cleanPassStreak: 0,
          isMastered: false,
          bestAccuracy: 0.72,
          bestStallCount: 3,
          attemptsCount: 3,
          updatedAtMs: 400,
        ),
      );

      final snap = await repo.getPlanForPiece('piece-1');
      expect(snap, isNotNull);
      final mastery = snap!.masteryFor('v1', 's1', 'p_0_3');
      expect(mastery?.isMastered, isTrue);
      expect(mastery?.bestAccuracy, closeTo(0.96, 0.001));
      expect(mastery?.bestStallCount, 0);
      expect(mastery?.attemptsCount, 3);

      final mistakes = await repo.listMistakeEvents(pieceId: 'piece-1');
      expect(mistakes, hasLength(1));
      expect(mistakes.single.expectedMidiNotes, const <int>[48, 52]);
      expect(mistakes.single.playedMidiNotes, const <int>[50]);
      expect(mistakes.single.hesitationMs, 1850);

      // resetPieceProgress clears mastery and mistakes while preserving the plan row.
      await repo.resetPieceProgress('piece-1');
      final afterReset = await repo.getPlanForPiece('piece-1');
      expect(afterReset, isNotNull);
      expect(afterReset!.masteryByKey, isEmpty);
      expect(afterReset.plan.weakSectionKey, isNull);
      expect(await repo.listMistakeEvents(pieceId: 'piece-1'), isEmpty);

      // deletePlanForPiece cascades cleanly.
      await repo.recordMastery(
        const SectionMasteryRecord(
          planId: 'plan-1',
          variantId: 'v1',
          stageKey: 's1',
          sectionKey: 'p_0_3',
          startMeasureIndex: 0,
          endMeasureIndex: 3,
          cleanPassStreak: 1,
          isMastered: false,
          bestAccuracy: 0.91,
          bestStallCount: 0,
          attemptsCount: 1,
          updatedAtMs: 500,
        ),
      );
      await repo.deletePlanForPiece('piece-1');
      expect(await repo.getPlanForPiece('piece-1'), isNull);
      expect(await repo.listPlans(), isEmpty);
    });
  });
}
