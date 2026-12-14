import 'dart:math' as math;

import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_repository.dart';

/// Pure-Dart in-memory [LearningRepository] used in tests and SQLite fallback startup.
final class InMemoryLearningRepository implements LearningRepository {
  final Map<String, LearningPlan> _plansByPieceId = <String, LearningPlan>{};
  final Map<String, Map<String, SectionMasteryRecord>> _masteryByPlanId =
      <String, Map<String, SectionMasteryRecord>>{};
  final List<PracticeMistakeEvent> _mistakes = <PracticeMistakeEvent>[];
  bool _closed = false;

  void _ensureOpen() {
    if (_closed) {
      throw const LearningStorageException('Learning repository is closed.');
    }
  }

  @override
  Future<List<LearningPlanSnapshot>> listPlans() async {
    _ensureOpen();
    final plans = _plansByPieceId.values.toList()
      ..sort((a, b) {
        final timeCmp = b.updatedAtMs.compareTo(a.updatedAtMs);
        return timeCmp != 0 ? timeCmp : a.pieceId.compareTo(b.pieceId);
      });
    return List<LearningPlanSnapshot>.unmodifiable(<LearningPlanSnapshot>[
      for (final plan in plans)
        LearningPlanSnapshot(
          plan: plan,
          masteryByKey: _masteryByPlanId[plan.id] ?? const {},
        ),
    ]);
  }

  @override
  Future<LearningPlanSnapshot?> getPlanForPiece(String pieceId) async {
    _ensureOpen();
    final plan = _plansByPieceId[pieceId];
    if (plan == null) {
      return null;
    }
    return LearningPlanSnapshot(
      plan: plan,
      masteryByKey: _masteryByPlanId[plan.id] ?? const {},
    );
  }

  @override
  Future<LearningPlan> upsertPlan(LearningPlan plan) async {
    _ensureOpen();
    final existing = _plansByPieceId[plan.pieceId];
    final stored = existing == null
        ? plan
        : LearningPlan(
            id: existing.id,
            pieceId: existing.pieceId,
            activeVariantId: plan.activeVariantId,
            activeStageKey: plan.activeStageKey,
            activeSectionKey: plan.activeSectionKey,
            activeMode: plan.activeMode,
            handOverride: plan.handOverride,
            weakStartMeasureIndex: plan.weakStartMeasureIndex,
            weakEndMeasureIndex: plan.weakEndMeasureIndex,
            weakSectionKey: plan.weakSectionKey,
            tempoTolerance: plan.tempoTolerance,
            tempoSpeedPercent: plan.tempoSpeedPercent,
            createdAtMs: existing.createdAtMs,
            updatedAtMs: plan.updatedAtMs,
          );
    _plansByPieceId[plan.pieceId] = stored;
    _masteryByPlanId.putIfAbsent(
      stored.id,
      () => <String, SectionMasteryRecord>{},
    );
    return stored;
  }

  @override
  Future<void> recordMastery(SectionMasteryRecord record) async {
    _ensureOpen();
    final planExists = _plansByPieceId.values.any((p) => p.id == record.planId);
    if (!planExists) {
      throw LearningStorageException(
        'Cannot record mastery for unknown plan ${record.planId}.',
      );
    }
    final map = _masteryByPlanId.putIfAbsent(
      record.planId,
      () => <String, SectionMasteryRecord>{},
    );
    final prev = map[record.key];
    if (prev == null) {
      map[record.key] = record;
      return;
    }
    final nextStall = switch ((prev.bestStallCount, record.bestStallCount)) {
      (final int a, final int b) => math.min(a, b),
      (final int a, null) => a,
      (null, final int b) => b,
      (null, null) => null,
    };
    map[record.key] = SectionMasteryRecord(
      planId: prev.planId,
      variantId: record.variantId,
      stageKey: record.stageKey,
      sectionKey: record.sectionKey,
      startMeasureIndex: record.startMeasureIndex,
      endMeasureIndex: record.endMeasureIndex,
      cleanPassStreak: record.cleanPassStreak,
      isMastered: prev.isMastered || record.isMastered,
      bestAccuracy: math.max(prev.bestAccuracy, record.bestAccuracy),
      bestStallCount: nextStall,
      attemptsCount: math.max(prev.attemptsCount, record.attemptsCount),
      bestTempoSpeedPercent: switch ((
        prev.bestTempoSpeedPercent,
        record.bestTempoSpeedPercent,
      )) {
        (final int a, final int b) => math.max(a, b),
        (final int a, null) => a,
        (null, final int b) => b,
        (null, null) => null,
      },
      bestTimingAccuracy: switch ((
        prev.bestTimingAccuracy,
        record.bestTimingAccuracy,
      )) {
        (final double a, final double b) => math.max(a, b),
        (final double a, null) => a,
        (null, final double b) => b,
        (null, null) => null,
      },
      updatedAtMs: record.updatedAtMs,
    );
  }

  @override
  Future<void> logMistakeEvents(List<PracticeMistakeEvent> events) async {
    _ensureOpen();
    for (final event in events) {
      final planExists = _plansByPieceId.values.any(
        (p) => p.id == event.planId,
      );
      if (!planExists) {
        throw LearningStorageException(
          'Cannot log mistake for unknown plan ${event.planId}.',
        );
      }
      _mistakes.removeWhere((existing) => existing.id == event.id);
      _mistakes.add(event);
    }
    final touchedPieceIds = <String>{for (final event in events) event.pieceId};
    for (final pieceId in touchedPieceIds) {
      _pruneMistakesForPiece(pieceId);
    }
  }

  void _pruneMistakesForPiece(String pieceId) {
    final matching = <(int index, PracticeMistakeEvent event)>[
      for (var i = 0; i < _mistakes.length; i += 1)
        if (_mistakes[i].pieceId == pieceId) (i, _mistakes[i]),
    ];
    if (matching.length <= learningMaxStoredMistakesPerPiece) {
      return;
    }
    matching.sort((a, b) {
      final timeCmp = b.$2.occurredAtMs.compareTo(a.$2.occurredAtMs);
      return timeCmp != 0 ? timeCmp : b.$1.compareTo(a.$1);
    });
    final dropIndices = <int>{
      for (final item in matching.skip(learningMaxStoredMistakesPerPiece))
        item.$1,
    };
    var writeIdx = 0;
    for (var readIdx = 0; readIdx < _mistakes.length; readIdx += 1) {
      if (!dropIndices.contains(readIdx)) {
        _mistakes[writeIdx] = _mistakes[readIdx];
        writeIdx += 1;
      }
    }
    _mistakes.length = writeIdx;
  }

  @override
  Future<List<PracticeMistakeEvent>> listMistakeEvents({
    String? pieceId,
    int limit = 100,
  }) async {
    _ensureOpen();
    final filtered =
        _mistakes.where((e) => pieceId == null || e.pieceId == pieceId).toList()
          ..sort((a, b) => b.occurredAtMs.compareTo(a.occurredAtMs));
    return List<PracticeMistakeEvent>.unmodifiable(
      filtered.take(math.max(0, limit)),
    );
  }

  @override
  Future<void> resetPieceProgress(String pieceId) async {
    _ensureOpen();
    final existing = _plansByPieceId[pieceId];
    if (existing == null) {
      return;
    }
    _masteryByPlanId[existing.id]?.clear();
    _mistakes.removeWhere((m) => m.pieceId == pieceId);
    _plansByPieceId[pieceId] = existing.copyWith(
      clearHandOverride: true,
      clearWeakSection: true,
    );
  }

  @override
  Future<void> deletePlanForPiece(String pieceId) async {
    _ensureOpen();
    final removed = _plansByPieceId.remove(pieceId);
    if (removed != null) {
      _masteryByPlanId.remove(removed.id);
    }
    _mistakes.removeWhere((m) => m.pieceId == pieceId);
  }

  @override
  Future<void> close() async {
    _closed = true;
  }
}
