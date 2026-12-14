import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:piano_exercises/features/piece_learning/data/sqlite_learning_codec.dart';
import 'package:piano_exercises/features/piece_learning/data/sqlite_learning_schema.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_repository.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

/// SQLite-backed [LearningRepository] using a dedicated `piece_learning.db` store.
final class SqliteLearningRepository implements LearningRepository {
  SqliteLearningRepository._(this._db);

  final sqflite.Database _db;

  /// Opens or initializes the `piece_learning.db` SQLite database.
  static Future<SqliteLearningRepository> open({
    sqflite.DatabaseFactory? databaseFactory,
    String? databasePath,
  }) async {
    final factory = databaseFactory ?? sqflite.databaseFactory;
    final path =
        databasePath ??
        p.join(await factory.getDatabasesPath(), learningDatabaseFileName);
    if (path != sqflite.inMemoryDatabasePath && path.isNotEmpty) {
      final parent = Directory(p.dirname(path));
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
    }
    try {
      final db = await factory.openDatabase(
        path,
        options: sqflite.OpenDatabaseOptions(
          version: learningSchemaVersion,
          onConfigure: configureLearningDatabase,
          onCreate: (db, _) => createLearningSchema(db),
        ),
      );
      return SqliteLearningRepository._(db);
    } on sqflite.DatabaseException catch (error) {
      throw LearningStorageException(
        'Failed to open piece learning DB: $error',
        cause: error,
      );
    }
  }

  @visibleForTesting
  Future<bool> debugIsForeignKeysEnabled() async {
    final rows = await _db.rawQuery('PRAGMA foreign_keys');
    return sqflite.Sqflite.firstIntValue(rows) == 1;
  }

  @override
  Future<List<LearningPlanSnapshot>> listPlans() => _guardSql(
    'list learning plans',
    () => _db.transaction((txn) async {
      final rows = await txn.query(
        'learning_plans',
        orderBy: 'updated_at_ms DESC, piece_id ASC',
      );
      if (rows.isEmpty) {
        return const <LearningPlanSnapshot>[];
      }
      final plans = <LearningPlan>[for (final row in rows) planFromSqlRow(row)];
      final masteryByPlan = await loadMasteryByPlan(
        txn,
        plans.map((p) => p.id).toList(growable: false),
      );
      return List<LearningPlanSnapshot>.unmodifiable(<LearningPlanSnapshot>[
        for (final plan in plans)
          LearningPlanSnapshot(
            plan: plan,
            masteryByKey: masteryByPlan[plan.id] ?? const {},
          ),
      ]);
    }),
  );

  @override
  Future<LearningPlanSnapshot?> getPlanForPiece(String pieceId) => _guardSql(
    'load learning plan for $pieceId',
    () => _db.transaction((txn) async {
      final rows = await txn.query(
        'learning_plans',
        where: 'piece_id = ?',
        whereArgs: <Object?>[pieceId],
        limit: 1,
      );
      if (rows.isEmpty) {
        return null;
      }
      final plan = planFromSqlRow(rows.first);
      final masteryByPlan = await loadMasteryByPlan(txn, <String>[plan.id]);
      return LearningPlanSnapshot(
        plan: plan,
        masteryByKey: masteryByPlan[plan.id] ?? const {},
      );
    }),
  );

  @override
  Future<LearningPlan> upsertPlan(LearningPlan plan) => _guardSql(
    'upsert learning plan',
    () => _db.transaction((txn) async {
      final updated = await txn.update(
        'learning_plans',
        planUpdateMap(plan),
        where: 'piece_id = ?',
        whereArgs: <Object?>[plan.pieceId],
      );
      if (updated == 0) {
        await txn.insert('learning_plans', planInsertMap(plan));
      }
      final rows = await txn.query(
        'learning_plans',
        where: 'piece_id = ?',
        whereArgs: <Object?>[plan.pieceId],
        limit: 1,
      );
      return planFromSqlRow(rows.first);
    }),
  );

  @override
  Future<void> recordMastery(SectionMasteryRecord record) => _guardSql(
    'persist section mastery',
    () => _db.transaction((txn) async {
      const whereClause =
          'plan_id = ? AND variant_id = ? AND stage_key = ? AND section_key = ?';
      final whereArgs = <Object?>[
        record.planId,
        record.variantId,
        record.stageKey,
        record.sectionKey,
      ];
      final existingRows = await txn.query(
        'section_mastery',
        where: whereClause,
        whereArgs: whereArgs,
        limit: 1,
      );
      final previous = existingRows.isEmpty
          ? null
          : masteryFromSqlRow(existingRows.first);
      final values = masteryToSqlMap(mergeMonotonicMastery(previous, record));
      if (previous == null) {
        await txn.insert('section_mastery', values);
      } else {
        await txn.update(
          'section_mastery',
          values,
          where: whereClause,
          whereArgs: whereArgs,
        );
      }
    }),
  );

  @override
  Future<void> logMistakeEvents(List<PracticeMistakeEvent> events) async {
    if (events.isEmpty) {
      return;
    }
    await _guardSql(
      'log mistake events',
      () => _db.transaction((txn) async {
        final batch = txn.batch();
        for (final event in events) {
          batch.insert(
            'practice_mistake_events',
            mistakeEventToSqlMap(event),
            conflictAlgorithm: sqflite.ConflictAlgorithm.replace,
          );
        }
        await batch.commit(noResult: true);
        final touchedPieceIds = <String>{
          for (final event in events) event.pieceId,
        };
        for (final pieceId in touchedPieceIds) {
          await txn.rawDelete(
            '''
DELETE FROM practice_mistake_events
WHERE piece_id = ?
  AND id NOT IN (
    SELECT id FROM practice_mistake_events
    WHERE piece_id = ?
    ORDER BY occurred_at_ms DESC, rowid DESC
    LIMIT ?
  )
''',
            <Object?>[pieceId, pieceId, learningMaxStoredMistakesPerPiece],
          );
        }
      }),
    );
  }

  @override
  Future<List<PracticeMistakeEvent>> listMistakeEvents({
    String? pieceId,
    int limit = 100,
  }) => _guardSql('list mistake events', () async {
    final rows = await _db.query(
      'practice_mistake_events',
      where: pieceId == null ? null : 'piece_id = ?',
      whereArgs: pieceId == null ? null : <Object?>[pieceId],
      orderBy: 'occurred_at_ms DESC',
      limit: limit < 0 ? 0 : limit,
    );
    return List<PracticeMistakeEvent>.unmodifiable(<PracticeMistakeEvent>[
      for (final row in rows) mistakeEventFromSqlRow(row),
    ]);
  });

  @override
  Future<void> resetPieceProgress(String pieceId) => _guardSql(
    'reset piece learning progress',
    () => _db.transaction((txn) async {
      final planRows = await txn.query(
        'learning_plans',
        columns: <String>['id'],
        where: 'piece_id = ?',
        whereArgs: <Object?>[pieceId],
        limit: 1,
      );
      if (planRows.isEmpty) {
        return;
      }
      final planId = requireLearningSqlString(
        planRows.first,
        'id',
        'learning_plans',
      );
      await txn.delete(
        'section_mastery',
        where: 'plan_id = ?',
        whereArgs: <Object?>[planId],
      );
      await txn.delete(
        'practice_mistake_events',
        where: 'piece_id = ?',
        whereArgs: <Object?>[pieceId],
      );
      await txn.update(
        'learning_plans',
        <String, Object?>{
          'hand_override': null,
          'weak_start_measure': null,
          'weak_end_measure': null,
          'weak_section_key': null,
        },
        where: 'id = ?',
        whereArgs: <Object?>[planId],
      );
    }),
  );

  @override
  Future<void> deletePlanForPiece(String pieceId) => _guardSql(
    'delete learning plan for $pieceId',
    () => _db.delete(
      'learning_plans',
      where: 'piece_id = ?',
      whereArgs: <Object?>[pieceId],
    ),
  );

  @override
  Future<void> close() async {
    if (_db.isOpen) {
      await _db.close();
    }
  }

  Future<T> _guardSql<T>(String action, Future<T> Function() run) async {
    try {
      return await run();
    } on sqflite.DatabaseException catch (error) {
      throw LearningStorageException('Failed to $action: $error', cause: error);
    }
  }
}
