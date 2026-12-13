import 'package:sqflite/sqflite.dart';

const int learningSchemaVersion = 1;
const String learningDatabaseFileName = 'piece_learning.db';

/// Enables SQLite foreign-key enforcement on every connection open.
Future<void> configureLearningDatabase(Database db) async {
  await db.execute('PRAGMA foreign_keys = ON;');
}

/// Creates v1 guided learning tables, pre-provisioning nullable Phase 2 tempo columns.
Future<void> createLearningSchema(Database db) async {
  await db.execute('''
CREATE TABLE IF NOT EXISTS learning_plans (
  id TEXT PRIMARY KEY,
  piece_id TEXT NOT NULL UNIQUE,
  active_variant_id TEXT NOT NULL,
  active_stage_key TEXT NOT NULL,
  active_section_key TEXT NOT NULL,
  active_mode TEXT NOT NULL,
  hand_override TEXT,
  weak_start_measure INTEGER,
  weak_end_measure INTEGER,
  weak_section_key TEXT,
  tempo_tolerance TEXT,
  tempo_speed_percent INTEGER,
  created_at_ms INTEGER NOT NULL,
  updated_at_ms INTEGER NOT NULL
)
''');
  await db.execute('''
CREATE INDEX IF NOT EXISTS idx_learning_plans_updated
  ON learning_plans(updated_at_ms DESC)
''');
  await db.execute('''
CREATE TABLE IF NOT EXISTS section_mastery (
  plan_id TEXT NOT NULL REFERENCES learning_plans(id) ON DELETE CASCADE,
  variant_id TEXT NOT NULL,
  stage_key TEXT NOT NULL,
  section_key TEXT NOT NULL,
  start_measure_index INTEGER NOT NULL,
  end_measure_index INTEGER NOT NULL,
  clean_pass_streak INTEGER NOT NULL,
  is_mastered INTEGER NOT NULL,
  best_accuracy REAL NOT NULL,
  best_stall_count INTEGER,
  attempts_count INTEGER NOT NULL,
  best_tempo_speed_percent INTEGER,
  best_timing_accuracy REAL,
  updated_at_ms INTEGER NOT NULL,
  PRIMARY KEY (plan_id, variant_id, stage_key, section_key)
)
''');
  await db.execute('''
CREATE INDEX IF NOT EXISTS idx_section_mastery_plan
  ON section_mastery(plan_id)
''');
  await db.execute('''
CREATE TABLE IF NOT EXISTS practice_mistake_events (
  id TEXT PRIMARY KEY,
  plan_id TEXT NOT NULL REFERENCES learning_plans(id) ON DELETE CASCADE,
  piece_id TEXT NOT NULL,
  variant_id TEXT NOT NULL,
  stage_key TEXT NOT NULL,
  section_key TEXT NOT NULL,
  measure_index INTEGER NOT NULL,
  slice_index INTEGER NOT NULL,
  clef TEXT NOT NULL,
  expected_midi_notes TEXT NOT NULL,
  played_midi_notes TEXT NOT NULL,
  hesitation_ms INTEGER NOT NULL,
  timing_offset_ms INTEGER,
  occurred_at_ms INTEGER NOT NULL
)
''');
  await db.execute('''
CREATE INDEX IF NOT EXISTS idx_mistake_events_piece_time
  ON practice_mistake_events(piece_id, occurred_at_ms DESC)
''');
}
