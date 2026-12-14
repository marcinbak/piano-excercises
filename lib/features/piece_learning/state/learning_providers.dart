import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/in_memory_learning_repository.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_repository.dart';
import 'package:piano_exercises/features/piece_learning/domain/phrase_chunker.dart';
import 'package:piano_exercises/features/piece_learning/domain/stage_ladder_builder.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_stage_mapper.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Persistence boundary for guided learning plans, mastery, and mistake events.
final learningRepositoryProvider = Provider<LearningRepository>((ref) {
  final repository = InMemoryLearningRepository();
  ref.onDispose(() {
    unawaited(repository.close());
  });
  return repository;
});

/// Wall-clock timestamp source (ms since epoch) for persisted learning plans/logs.
final learningClockMsProvider = Provider<int Function()>((ref) {
  return () => DateTime.now().millisecondsSinceEpoch;
});

/// Generates unique alphanumeric IDs for learning plans and mistake events.
final learningIdGeneratorProvider = Provider<String Function()>((ref) {
  var counter = 0;
  final random = math.Random.secure();
  return () {
    counter += 1;
    final micros = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final salt = random.nextInt(0x7fffffff).toRadixString(36);
    return 'l_${micros}_${counter}_$salt';
  };
});

/// Loaded [Piece] paired with parsed scores keyed by `variant.id`.
final class LearningPieceBundle {
  LearningPieceBundle({
    required this.piece,
    required Map<String, Score> scoresByVariantId,
  }) : scoresByVariantId = Map<String, Score>.unmodifiable(scoresByVariantId);

  final Piece piece;
  final Map<String, Score> scoresByVariantId;
}

/// Loads live [Piece] metadata and all variant [Score]s for guided learning.
final learningPieceBundleProvider = FutureProvider.autoDispose
    .family<LearningPieceBundle, String>((ref, pieceId) async {
      ref.watch(catalogMutationVersionProvider);
      final piece = await ref
          .watch(catalogRepositoryProvider)
          .getPieceById(pieceId);
      if (piece == null) {
        throw const LearningStorageException(
          'Piece is no longer in your Library.',
        );
      }
      final fileStore = ref.watch(scoreFileStoreProvider);
      final parser = ref.watch(scoreParserProvider);
      final scores = <String, Score>{};
      for (final variant in piece.variants) {
        final bytes = await fileStore.readScoreBytes(
          variant.storedRelativePath,
        );
        scores[variant.id] = parser
            .parseBytes(bytes, fileName: variant.fileName)
            .score;
      }
      return LearningPieceBundle(piece: piece, scoresByVariantId: scores);
    }, retry: (_, _) => null);

/// Loads and parses all variant scores for a catalog [Piece].
final pieceVariantScoresProvider = FutureProvider.autoDispose
    .family<Map<String, Score>, Piece>((ref, piece) async {
      ref.watch(catalogMutationVersionProvider);
      final fileStore = ref.watch(scoreFileStoreProvider);
      final parser = ref.watch(scoreParserProvider);
      final scores = <String, Score>{};
      for (final variant in piece.variants) {
        final bytes = await fileStore.readScoreBytes(
          variant.storedRelativePath,
        );
        scores[variant.id] = parser
            .parseBytes(bytes, fileName: variant.fileName)
            .score;
      }
      return Map<String, Score>.unmodifiable(scores);
    }, retry: (_, _) => null);

/// Manages persisted guided learning plans and hub-level lifecycle mutations.
class LearningPlansController
    extends AsyncNotifier<List<LearningPlanSnapshot>> {
  final Set<String> _startingPieceIds = <String>{};

  @override
  Future<List<LearningPlanSnapshot>> build() async {
    final repository = ref.watch(learningRepositoryProvider);
    return repository.listPlans();
  }

  Future<void> refresh() async {
    state = const AsyncLoading<List<LearningPlanSnapshot>>();
    final repository = ref.read(learningRepositoryProvider);
    state = await AsyncValue.guard(repository.listPlans);
  }

  /// Idempotently creates or resumes the single active [LearningPlan] for [piece].
  Future<LearningPlanSnapshot?> startOrResumePiece(
    Piece piece,
    Map<String, Score> scoresByVariantId,
  ) async {
    if (_startingPieceIds.contains(piece.id)) {
      return null;
    }
    _startingPieceIds.add(piece.id);
    try {
      final repository = ref.read(learningRepositoryProvider);
      final nowMs = ref.read(learningClockMsProvider)();
      final stages = StageLadderBuilder.build(
        LearningStageMapper.toVariantInputs(piece, scoresByVariantId),
      );
      if (stages.isEmpty) {
        throw const LearningStorageException(
          'No playable stages could be generated for this piece.',
        );
      }

      final existing = await repository.getPlanForPiece(piece.id);
      if (existing != null) {
        final anchoredStage = StageLadderBuilder.reanchorStage(
          previousStageKey: existing.plan.activeStageKey,
          previousVariantId: existing.plan.activeVariantId,
          stages: stages,
        )!;
        final rawScore = scoresByVariantId[anchoredStage.variantId];
        final measureCount = rawScore?.measures.length ?? 0;
        final anchoredSection = PhraseChunker.reanchorSection(
          previousSectionKey: existing.plan.activeSectionKey,
          previousStartMeasure: existing.plan.weakStartMeasureIndex,
          previousEndMeasure: existing.plan.weakEndMeasureIndex,
          sections: anchoredStage.sections,
          measureCount: measureCount,
        );
        final updatedPlan = await repository.upsertPlan(
          existing.plan.copyWith(
            activeVariantId: anchoredStage.variantId,
            activeStageKey: anchoredStage.stageKey,
            activeSectionKey:
                anchoredSection?.sectionKey ??
                anchoredStage.sections.first.sectionKey,
            updatedAtMs: nowMs,
          ),
        );
        await _reloadPlans();
        return LearningPlanSnapshot(
          plan: updatedPlan,
          masteryByKey: existing.masteryByKey,
        );
      }

      final firstStage = stages.first;
      final firstSection = firstStage.sections.first;
      final created = await repository.upsertPlan(
        LearningPlan(
          id: ref.read(learningIdGeneratorProvider)(),
          pieceId: piece.id,
          activeVariantId: firstStage.variantId,
          activeStageKey: firstStage.stageKey,
          activeSectionKey: firstSection.sectionKey,
          activeMode: LearningMode.wait,
          createdAtMs: nowMs,
          updatedAtMs: nowMs,
        ),
      );
      await _reloadPlans();
      return LearningPlanSnapshot(plan: created);
    } finally {
      _startingPieceIds.remove(piece.id);
    }
  }

  /// Saves an updated [LearningPlan] and refreshes the hub snapshot list.
  Future<LearningPlan> savePlan(LearningPlan plan) async {
    final saved = await ref.read(learningRepositoryProvider).upsertPlan(plan);
    await _reloadPlans();
    return saved;
  }

  /// Persists a monotonic section mastery update and refreshes the hub list.
  Future<void> recordMastery(SectionMasteryRecord record) async {
    await ref.read(learningRepositoryProvider).recordMastery(record);
    await _reloadPlans();
  }

  /// Persists structured mistake/hesitation telemetry rows.
  Future<void> logMistakeEvents(List<PracticeMistakeEvent> events) async {
    if (events.isEmpty) {
      return;
    }
    await ref.read(learningRepositoryProvider).logMistakeEvents(events);
  }

  /// Clears mastery and mistake history for [pieceId].
  Future<void> resetPieceProgress(String pieceId) async {
    await ref.read(learningRepositoryProvider).resetPieceProgress(pieceId);
    await _reloadPlans();
  }

  /// Deletes the learning plan (and cascading child records) for [pieceId].
  Future<void> deletePlan(String pieceId) async {
    await ref.read(learningRepositoryProvider).deletePlanForPiece(pieceId);
    await _reloadPlans();
  }

  Future<void> _reloadPlans() async {
    if (!ref.mounted) {
      return;
    }
    final plans = await ref.read(learningRepositoryProvider).listPlans();
    if (ref.mounted) {
      state = AsyncData<List<LearningPlanSnapshot>>(plans);
    }
  }
}

final learningPlansProvider =
    AsyncNotifierProvider<LearningPlansController, List<LearningPlanSnapshot>>(
      LearningPlansController.new,
    );
