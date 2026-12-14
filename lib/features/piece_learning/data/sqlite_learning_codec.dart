import 'dart:convert';
import 'dart:math' as math;

import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_repository.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

const int learningSqlBatchSize = 400;

/// Serializes mutable fields of [plan] for `UPDATE learning_plans`.
Map<String, Object?> planUpdateMap(LearningPlan plan) {
  return <String, Object?>{
    'active_variant_id': plan.activeVariantId,
    'active_stage_key': plan.activeStageKey,
    'active_section_key': plan.activeSectionKey,
    'active_mode': plan.activeMode.name,
    'hand_override': plan.handOverride?.name,
    'weak_start_measure': plan.weakStartMeasureIndex,
    'weak_end_measure': plan.weakEndMeasureIndex,
    'weak_section_key': plan.weakSectionKey,
    'tempo_tolerance': plan.tempoTolerance?.name,
    'tempo_speed_percent': plan.tempoSpeedPercent,
    'updated_at_ms': plan.updatedAtMs,
  };
}

/// Serializes all fields of [plan] for `INSERT INTO learning_plans`.
Map<String, Object?> planInsertMap(LearningPlan plan) {
  return <String, Object?>{
    'id': plan.id,
    'piece_id': plan.pieceId,
    'created_at_ms': plan.createdAtMs,
    ...planUpdateMap(plan),
  };
}

/// Deserializes one `learning_plans` row into a [LearningPlan].
LearningPlan planFromSqlRow(Map<String, Object?> row) {
  const table = 'learning_plans';
  final rawHand = _optionalString(row, 'hand_override', table);
  final rawTolerance = _optionalString(row, 'tempo_tolerance', table);
  return LearningPlan(
    id: requireLearningSqlString(row, 'id', table),
    pieceId: requireLearningSqlString(row, 'piece_id', table),
    activeVariantId: requireLearningSqlString(row, 'active_variant_id', table),
    activeStageKey: requireLearningSqlString(row, 'active_stage_key', table),
    activeSectionKey: requireLearningSqlString(
      row,
      'active_section_key',
      table,
    ),
    activeMode: _enumByNameOr(
      LearningMode.values,
      requireLearningSqlString(row, 'active_mode', table),
      LearningMode.wait,
    ),
    handOverride: rawHand == null
        ? null
        : _enumByNameOrNull(LearningHandScope.values, rawHand),
    weakStartMeasureIndex: _optionalInt(row, 'weak_start_measure', table),
    weakEndMeasureIndex: _optionalInt(row, 'weak_end_measure', table),
    weakSectionKey: _optionalString(row, 'weak_section_key', table),
    tempoTolerance: rawTolerance == null
        ? null
        : _enumByNameOrNull(TimingTolerancePreset.values, rawTolerance),
    tempoSpeedPercent: _optionalInt(row, 'tempo_speed_percent', table),
    createdAtMs: _requireInt(row, 'created_at_ms', table),
    updatedAtMs: _requireInt(row, 'updated_at_ms', table),
  );
}

/// Serializes [record] into SQLite columns for `section_mastery`.
Map<String, Object?> masteryToSqlMap(SectionMasteryRecord record) {
  return <String, Object?>{
    'plan_id': record.planId,
    'variant_id': record.variantId,
    'stage_key': record.stageKey,
    'section_key': record.sectionKey,
    'start_measure_index': record.startMeasureIndex,
    'end_measure_index': record.endMeasureIndex,
    'clean_pass_streak': record.cleanPassStreak,
    'is_mastered': record.isMastered ? 1 : 0,
    'best_accuracy': record.bestAccuracy,
    'best_stall_count': record.bestStallCount,
    'attempts_count': record.attemptsCount,
    'best_tempo_speed_percent': record.bestTempoSpeedPercent,
    'best_timing_accuracy': record.bestTimingAccuracy,
    'updated_at_ms': record.updatedAtMs,
  };
}

/// Deserializes one `section_mastery` row.
SectionMasteryRecord masteryFromSqlRow(Map<String, Object?> row) {
  const table = 'section_mastery';
  return SectionMasteryRecord(
    planId: requireLearningSqlString(row, 'plan_id', table),
    variantId: requireLearningSqlString(row, 'variant_id', table),
    stageKey: requireLearningSqlString(row, 'stage_key', table),
    sectionKey: requireLearningSqlString(row, 'section_key', table),
    startMeasureIndex: _requireInt(row, 'start_measure_index', table),
    endMeasureIndex: _requireInt(row, 'end_measure_index', table),
    cleanPassStreak: _requireInt(row, 'clean_pass_streak', table),
    isMastered: _requireInt(row, 'is_mastered', table) != 0,
    bestAccuracy: _requireDouble(row, 'best_accuracy', table),
    bestStallCount: _optionalInt(row, 'best_stall_count', table),
    attemptsCount: _requireInt(row, 'attempts_count', table),
    bestTempoSpeedPercent: _optionalInt(row, 'best_tempo_speed_percent', table),
    bestTimingAccuracy: _optionalDouble(row, 'best_timing_accuracy', table),
    updatedAtMs: _requireInt(row, 'updated_at_ms', table),
  );
}

/// Merges [incoming] with an optional [previous] mastery record monotonically.
SectionMasteryRecord mergeMonotonicMastery(
  SectionMasteryRecord? previous,
  SectionMasteryRecord incoming,
) {
  if (previous == null) {
    return incoming;
  }
  final nextStall = switch ((
    previous.bestStallCount,
    incoming.bestStallCount,
  )) {
    (final int a, final int b) => math.min(a, b),
    (final int a, null) => a,
    (null, final int b) => b,
    (null, null) => null,
  };
  return SectionMasteryRecord(
    planId: previous.planId,
    variantId: incoming.variantId,
    stageKey: incoming.stageKey,
    sectionKey: incoming.sectionKey,
    startMeasureIndex: incoming.startMeasureIndex,
    endMeasureIndex: incoming.endMeasureIndex,
    cleanPassStreak: incoming.cleanPassStreak,
    isMastered: previous.isMastered || incoming.isMastered,
    bestAccuracy: math.max(previous.bestAccuracy, incoming.bestAccuracy),
    bestStallCount: nextStall,
    attemptsCount: math.max(previous.attemptsCount, incoming.attemptsCount),
    bestTempoSpeedPercent: switch ((
      previous.bestTempoSpeedPercent,
      incoming.bestTempoSpeedPercent,
    )) {
      (final int a, final int b) => math.max(a, b),
      (final int a, null) => a,
      (null, final int b) => b,
      (null, null) => null,
    },
    bestTimingAccuracy: switch ((
      previous.bestTimingAccuracy,
      incoming.bestTimingAccuracy,
    )) {
      (final double a, final double b) => math.max(a, b),
      (final double a, null) => a,
      (null, final double b) => b,
      (null, null) => null,
    },
    updatedAtMs: incoming.updatedAtMs,
  );
}

/// Serializes [event] for `INSERT INTO practice_mistake_events`.
Map<String, Object?> mistakeEventToSqlMap(PracticeMistakeEvent event) {
  return <String, Object?>{
    'id': event.id,
    'plan_id': event.planId,
    'piece_id': event.pieceId,
    'variant_id': event.variantId,
    'stage_key': event.stageKey,
    'section_key': event.sectionKey,
    'measure_index': event.measureIndex,
    'slice_index': event.sliceIndex,
    'clef': event.clef.name,
    'expected_midi_notes': jsonEncode(event.expectedMidiNotes),
    'played_midi_notes': jsonEncode(event.playedMidiNotes),
    'hesitation_ms': event.hesitationMs,
    'timing_offset_ms': event.timingOffsetMs,
    'occurred_at_ms': event.occurredAtMs,
  };
}

/// Deserializes one `practice_mistake_events` row.
PracticeMistakeEvent mistakeEventFromSqlRow(Map<String, Object?> row) {
  const table = 'practice_mistake_events';
  return PracticeMistakeEvent(
    id: requireLearningSqlString(row, 'id', table),
    planId: requireLearningSqlString(row, 'plan_id', table),
    pieceId: requireLearningSqlString(row, 'piece_id', table),
    variantId: requireLearningSqlString(row, 'variant_id', table),
    stageKey: requireLearningSqlString(row, 'stage_key', table),
    sectionKey: requireLearningSqlString(row, 'section_key', table),
    measureIndex: _requireInt(row, 'measure_index', table),
    sliceIndex: _requireInt(row, 'slice_index', table),
    clef: _enumByNameOr(
      Clef.values,
      requireLearningSqlString(row, 'clef', table),
      Clef.treble,
    ),
    expectedMidiNotes: _decodeMidiList(
      requireLearningSqlString(row, 'expected_midi_notes', table),
    ),
    playedMidiNotes: _decodeMidiList(
      requireLearningSqlString(row, 'played_midi_notes', table),
    ),
    hesitationMs: _requireInt(row, 'hesitation_ms', table),
    timingOffsetMs: _optionalInt(row, 'timing_offset_ms', table),
    occurredAtMs: _requireInt(row, 'occurred_at_ms', table),
  );
}

/// Batch-loads `section_mastery` rows grouped by `plan_id`.
Future<Map<String, Map<String, SectionMasteryRecord>>> loadMasteryByPlan(
  sqflite.DatabaseExecutor db,
  List<String> planIds,
) async {
  final grouped = <String, Map<String, SectionMasteryRecord>>{};
  for (var start = 0; start < planIds.length; start += learningSqlBatchSize) {
    final end = math.min(start + learningSqlBatchSize, planIds.length);
    final chunk = planIds.sublist(start, end);
    final placeholders = List<String>.filled(chunk.length, '?').join(', ');
    final rows = await db.query(
      'section_mastery',
      where: 'plan_id IN ($placeholders)',
      whereArgs: chunk,
    );
    for (final row in rows) {
      final record = masteryFromSqlRow(row);
      grouped.putIfAbsent(
        record.planId,
        () => <String, SectionMasteryRecord>{},
      )[record.key] = record;
    }
  }
  return grouped;
}

/// Validates a required non-null `String` column in a SQLite [row].
String requireLearningSqlString(
  Map<String, Object?> row,
  String column,
  String table,
) {
  final value = row[column];
  if (value is String) {
    return value;
  }
  throw LearningStorageException(
    'Malformed $table row: expected String for "$column", got ${value.runtimeType}.',
  );
}

String? _optionalString(Map<String, Object?> row, String column, String table) {
  final value = row[column];
  if (value == null || value is String) {
    return value as String?;
  }
  throw LearningStorageException(
    'Malformed $table row: expected String? for "$column", got ${value.runtimeType}.',
  );
}

int _requireInt(Map<String, Object?> row, String column, String table) {
  final value = row[column];
  if (value is int) {
    return value;
  }
  throw LearningStorageException(
    'Malformed $table row: expected int for "$column", got ${value.runtimeType}.',
  );
}

int? _optionalInt(Map<String, Object?> row, String column, String table) {
  final value = row[column];
  if (value == null || value is int) {
    return value as int?;
  }
  throw LearningStorageException(
    'Malformed $table row: expected int? for "$column", got ${value.runtimeType}.',
  );
}

double _requireDouble(Map<String, Object?> row, String column, String table) {
  final value = row[column];
  if (value is num) {
    return value.toDouble();
  }
  throw LearningStorageException(
    'Malformed $table row: expected num for "$column", got ${value.runtimeType}.',
  );
}

double? _optionalDouble(Map<String, Object?> row, String column, String table) {
  final value = row[column];
  if (value == null) {
    return null;
  }
  if (value is num) {
    return value.toDouble();
  }
  throw LearningStorageException(
    'Malformed $table row: expected num? for "$column", got ${value.runtimeType}.',
  );
}

List<int> _decodeMidiList(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List<Object?>) {
      throw const FormatException('Expected JSON array of ints.');
    }
    return <int>[
      for (final value in decoded)
        if (value is num)
          value.toInt()
        else
          throw FormatException('Invalid MIDI entry: $value'),
    ];
  } on Object catch (error) {
    throw LearningStorageException(
      'Corrupt MIDI note list payload in mistake log: $error',
      cause: error,
    );
  }
}

T _enumByNameOr<T extends Enum>(List<T> values, String? raw, T fallback) {
  if (raw == null) {
    return fallback;
  }
  return _enumByNameOrNull(values, raw) ?? fallback;
}

T? _enumByNameOrNull<T extends Enum>(List<T> values, String raw) {
  for (final value in values) {
    if (value.name == raw) {
      return value;
    }
  }
  return null;
}
