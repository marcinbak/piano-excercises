import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';

export 'package:piano_exercises/features/piece_learning/domain/practice_mistake_event.dart'
    show PracticeMistakeEvent;

/// Persistent mastery state for one `(variantId, stageKey, sectionKey)` tuple.
final class SectionMasteryRecord {
  const SectionMasteryRecord({
    required this.planId,
    required this.variantId,
    required this.stageKey,
    required this.sectionKey,
    required this.startMeasureIndex,
    required this.endMeasureIndex,
    required this.cleanPassStreak,
    required this.isMastered,
    required this.bestAccuracy,
    this.bestStallCount,
    required this.attemptsCount,
    this.bestTempoSpeedPercent,
    this.bestTimingAccuracy,
    required this.updatedAtMs,
  });

  final String planId;
  final String variantId;
  final String stageKey;
  final String sectionKey;
  final int startMeasureIndex;
  final int endMeasureIndex;
  final int cleanPassStreak;
  final bool isMastered;
  final double bestAccuracy;
  final int? bestStallCount;
  final int attemptsCount;
  final int? bestTempoSpeedPercent;
  final double? bestTimingAccuracy;
  final int updatedAtMs;

  bool get isTempoMastered => (bestTempoSpeedPercent ?? 0) >= 100;

  static String compositeKey(
    String variantId,
    String stageKey,
    String sectionKey,
  ) => '$variantId::$stageKey::$sectionKey';

  String get key => compositeKey(variantId, stageKey, sectionKey);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SectionMasteryRecord &&
            other.planId == planId &&
            other.variantId == variantId &&
            other.stageKey == stageKey &&
            other.sectionKey == sectionKey &&
            other.startMeasureIndex == startMeasureIndex &&
            other.endMeasureIndex == endMeasureIndex &&
            other.cleanPassStreak == cleanPassStreak &&
            other.isMastered == isMastered &&
            other.bestAccuracy == bestAccuracy &&
            other.bestStallCount == bestStallCount &&
            other.attemptsCount == attemptsCount &&
            other.bestTempoSpeedPercent == bestTempoSpeedPercent &&
            other.bestTimingAccuracy == bestTimingAccuracy &&
            other.updatedAtMs == updatedAtMs);
  }

  @override
  int get hashCode => Object.hash(
    planId,
    variantId,
    stageKey,
    sectionKey,
    startMeasureIndex,
    endMeasureIndex,
    cleanPassStreak,
    isMastered,
    bestAccuracy,
    bestStallCount,
    attemptsCount,
    bestTempoSpeedPercent,
    bestTimingAccuracy,
    updatedAtMs,
  );
}

/// Persistent active learning plan (at most one per `pieceId`).
final class LearningPlan {
  const LearningPlan({
    required this.id,
    required this.pieceId,
    required this.activeVariantId,
    required this.activeStageKey,
    required this.activeSectionKey,
    this.activeMode = LearningMode.wait,
    this.handOverride,
    this.weakStartMeasureIndex,
    this.weakEndMeasureIndex,
    this.weakSectionKey,
    this.tempoTolerance,
    this.tempoSpeedPercent,
    required this.createdAtMs,
    required this.updatedAtMs,
  });

  final String id;
  final String pieceId;
  final String activeVariantId;
  final String activeStageKey;
  final String activeSectionKey;
  final LearningMode activeMode;
  final LearningHandScope? handOverride;
  final int? weakStartMeasureIndex;
  final int? weakEndMeasureIndex;
  final String? weakSectionKey;
  final TimingTolerancePreset? tempoTolerance;
  final int? tempoSpeedPercent;
  final int createdAtMs;
  final int updatedAtMs;

  LearningPlan copyWith({
    String? id,
    String? activeVariantId,
    String? activeStageKey,
    String? activeSectionKey,
    LearningMode? activeMode,
    LearningHandScope? handOverride,
    bool clearHandOverride = false,
    int? weakStartMeasureIndex,
    int? weakEndMeasureIndex,
    String? weakSectionKey,
    bool clearWeakSection = false,
    TimingTolerancePreset? tempoTolerance,
    int? tempoSpeedPercent,
    int? updatedAtMs,
  }) {
    return LearningPlan(
      id: id ?? this.id,
      pieceId: pieceId,
      activeVariantId: activeVariantId ?? this.activeVariantId,
      activeStageKey: activeStageKey ?? this.activeStageKey,
      activeSectionKey: activeSectionKey ?? this.activeSectionKey,
      activeMode: activeMode ?? this.activeMode,
      handOverride: clearHandOverride
          ? null
          : (handOverride ?? this.handOverride),
      weakStartMeasureIndex: clearWeakSection
          ? null
          : (weakStartMeasureIndex ?? this.weakStartMeasureIndex),
      weakEndMeasureIndex: clearWeakSection
          ? null
          : (weakEndMeasureIndex ?? this.weakEndMeasureIndex),
      weakSectionKey: clearWeakSection
          ? null
          : (weakSectionKey ?? this.weakSectionKey),
      tempoTolerance: tempoTolerance ?? this.tempoTolerance,
      tempoSpeedPercent: tempoSpeedPercent ?? this.tempoSpeedPercent,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is LearningPlan &&
            other.id == id &&
            other.pieceId == pieceId &&
            other.activeVariantId == activeVariantId &&
            other.activeStageKey == activeStageKey &&
            other.activeSectionKey == activeSectionKey &&
            other.activeMode == activeMode &&
            other.handOverride == handOverride &&
            other.weakStartMeasureIndex == weakStartMeasureIndex &&
            other.weakEndMeasureIndex == weakEndMeasureIndex &&
            other.weakSectionKey == weakSectionKey &&
            other.tempoTolerance == tempoTolerance &&
            other.tempoSpeedPercent == tempoSpeedPercent &&
            other.createdAtMs == createdAtMs &&
            other.updatedAtMs == updatedAtMs);
  }

  @override
  int get hashCode => Object.hash(
    id,
    pieceId,
    activeVariantId,
    activeStageKey,
    activeSectionKey,
    activeMode,
    handOverride,
    weakStartMeasureIndex,
    weakEndMeasureIndex,
    weakSectionKey,
    tempoTolerance,
    tempoSpeedPercent,
    createdAtMs,
    updatedAtMs,
  );
}

/// Aggregated learning plan paired with all persisted section mastery rows.
final class LearningPlanSnapshot {
  LearningPlanSnapshot({
    required this.plan,
    Map<String, SectionMasteryRecord> masteryByKey =
        const <String, SectionMasteryRecord>{},
  }) : masteryByKey = Map<String, SectionMasteryRecord>.unmodifiable(
         masteryByKey,
       );

  final LearningPlan plan;
  final Map<String, SectionMasteryRecord> masteryByKey;

  SectionMasteryRecord? masteryFor(
    String variantId,
    String stageKey,
    String sectionKey,
  ) {
    return masteryByKey[SectionMasteryRecord.compositeKey(
      variantId,
      stageKey,
      sectionKey,
    )];
  }

  bool isSectionMastered(String variantId, String stageKey, String sectionKey) {
    return masteryFor(variantId, stageKey, sectionKey)?.isMastered ?? false;
  }

  int masteredCountForStage(LearningStage stage) {
    var count = 0;
    for (final section in stage.sections) {
      if (isSectionMastered(
        stage.variantId,
        stage.stageKey,
        section.sectionKey,
      )) {
        count += 1;
      }
    }
    return count;
  }

  int get totalMasteredSections =>
      masteryByKey.values.where((record) => record.isMastered).length;
}
