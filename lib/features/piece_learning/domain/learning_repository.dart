import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';

/// Maximum persisted mistake events retained per piece after pruning.
const int learningMaxStoredMistakesPerPiece = 500;

/// Persistence exception thrown by [LearningRepository] implementations.
final class LearningStorageException implements Exception {
  const LearningStorageException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() => 'LearningStorageException($message)';
}

/// Persistence boundary for guided piece learning plans, mastery, and mistake telemetry.
abstract interface class LearningRepository {
  /// Returns all active learning plans ordered by most recently updated first.
  Future<List<LearningPlanSnapshot>> listPlans();

  /// Loads the active learning plan and mastery records for [pieceId], or `null`.
  Future<LearningPlanSnapshot?> getPlanForPiece(String pieceId);

  /// Creates or updates the single plan for `plan.pieceId` without cascading child deletions.
  Future<LearningPlan> upsertPlan(LearningPlan plan);

  /// Persists monotonic section mastery (`isMastered` never downgrades automatically).
  Future<void> recordMastery(SectionMasteryRecord record);

  /// Appends structured Wait-Mode/Tempo-Mode mistake & stall telemetry rows.
  Future<void> logMistakeEvents(List<PracticeMistakeEvent> events);

  /// Lists recent mistake events (newest first), optionally scoped to [pieceId].
  Future<List<PracticeMistakeEvent>> listMistakeEvents({
    String? pieceId,
    int limit = 100,
  });

  /// Clears mastery & mistake logs for [pieceId] while resetting active weak markers.
  Future<void> resetPieceProgress(String pieceId);

  /// Deletes the learning plan (and cascading mastery/mistake rows) for [pieceId].
  Future<void> deletePlanForPiece(String pieceId);

  /// Releases underlying storage resources.
  Future<void> close();
}
