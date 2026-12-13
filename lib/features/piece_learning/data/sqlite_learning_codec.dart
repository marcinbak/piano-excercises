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
  final rawHand = row['hand_override'] as String?;
  final rawTolerance = row['tempo_tolerance'] as String?;
  return LearningPlan(
    id: row['id']! as String,
    pieceId: row['piece_id']! as String,
    activeVariantId: row['active_variant_id']! as String,
    activeStageKey: row['active_stage_key']! as String,
    activeSectionKey: row['active_section_key']! as String,
    activeMode: _enumByNameOr(
      LearningMode.values,
      row['active_mode'] as String?,
      LearningMode.wait,
    ),
    handOverride: rawHand == null
        ? null
        : _enumByNameOrNull(LearningHandScope.values, rawHand),
    weakStartMeasureIndex: row['weak_start_measure'] as int?,
    weakEndMeasureIndex: row['weak_end_measure'] as int?,
    weakSectionKey: row['weak_section_key'] as String?,
    tempoTolerance: rawTolerance == null
        ? null
        : _enumByNameOrNull(TimingTolerancePreset.values, rawTolerance),
    tempoSpeedPercent: row['tempo_speed_percent'] as int?,
    createdAtMs: row['created_at_ms']! as int,
    updatedAtMs: row['updated_at_ms']! as int,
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
  return SectionMasteryRecord(
    planId: row['plan_id']! as String,
    variantId: row['variant_id']! as String,
    stageKey: row['stage_key']! as String,
    sectionKey: row['section_key']! as String,
    startMeasureIndex: row['start_measure_index']! as int,
    endMeasureIndex: row['end_measure_index']! as int,
    cleanPassStreak: row['clean_pass_streak']! as int,
    isMastered: (row['is_mastered']! as int) != 0,
    bestAccuracy: (row['best_accuracy']! as num).toDouble(),
    bestStallCount: row['best_stall_count'] as int?,
    attemptsCount: row['attempts_count']! as int,
    bestTempoSpeedPercent: row['best_tempo_speed_percent'] as int?,
    bestTimingAccuracy: (row['best_timing_accuracy'] as num?)?.toDouble(),
    updatedAtMs: row['updated_at_ms']! as int,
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
    bestTempoSpeedPercent:
        incoming.bestTempoSpeedPercent ?? previous.bestTempoSpeedPercent,
    bestTimingAccuracy:
        incoming.bestTimingAccuracy ?? previous.bestTimingAccuracy,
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
  return PracticeMistakeEvent(
    id: row['id']! as String,
    planId: row['plan_id']! as String,
    pieceId: row['piece_id']! as String,
    variantId: row['variant_id']! as String,
    stageKey: row['stage_key']! as String,
    sectionKey: row['section_key']! as String,
    measureIndex: row['measure_index']! as int,
    sliceIndex: row['slice_index']! as int,
    clef: _enumByNameOr(Clef.values, row['clef'] as String?, Clef.treble),
    expectedMidiNotes: _decodeMidiList(row['expected_midi_notes']! as String),
    playedMidiNotes: _decodeMidiList(row['played_midi_notes']! as String),
    hesitationMs: row['hesitation_ms']! as int,
    timingOffsetMs: row['timing_offset_ms'] as int?,
    occurredAtMs: row['occurred_at_ms']! as int,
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

List<int> _decodeMidiList(String rawJson) {
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is! List<Object?>) {
      throw const FormatException('Expected JSON array of ints.');
    }
    return <int>[for (final value in decoded) (value! as num).toInt()];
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
