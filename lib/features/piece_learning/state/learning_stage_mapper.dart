import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/wait_mode_telemetry.dart';
import 'package:piano_exercises/features/piece_practice/piece_practice.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Bridges pure-Dart `piece_learning/domain/` models with `catalog` and `piece_practice`.
abstract final class LearningStageMapper {
  /// Builds sorted [LearningStageVariantInput] items from [piece] and parsed [scoresByVariantId].
  static List<LearningStageVariantInput> toVariantInputs(
    Piece piece,
    Map<String, Score> scoresByVariantId,
  ) {
    final inputs = <LearningStageVariantInput>[];
    for (final variant in piece.variants) {
      final score = scoresByVariantId[variant.id];
      if (score != null) {
        inputs.add(
          LearningStageVariantInput(
            variantId: variant.id,
            difficultyTier: variant.difficultyTier.tier,
            variantLabel: variant.label,
            score: score,
          ),
        );
      }
    }
    return inputs;
  }

  static HandMode toHandMode(LearningHandScope scope) {
    return switch (scope) {
      LearningHandScope.right => HandMode.right,
      LearningHandScope.left => HandMode.left,
      LearningHandScope.both => HandMode.both,
    };
  }

  static LearningHandScope fromHandMode(HandMode mode) {
    return switch (mode) {
      HandMode.right => LearningHandScope.right,
      HandMode.left => LearningHandScope.left,
      HandMode.both => LearningHandScope.both,
    };
  }

  /// Resolves [ScoreSimplificationOptions] for [stage] and optional [whiteKeysOverride].
  static ScoreSimplificationOptions toSimplificationOptions(
    LearningStage stage, {
    bool? whiteKeysOverride,
  }) {
    final useWhiteKeys =
        whiteKeysOverride ?? (stage.keyMode == LearningKeyMode.naturalKey);
    return ScoreSimplificationOptions(
      keyMode: useWhiteKeys
          ? KeySimplificationMode.naturalKey
          : KeySimplificationMode.original,
      voiceMode: switch (stage.voiceMode) {
        LearningVoiceMode.melodyOnly => VoiceReductionMode.melodyOnly,
        LearningVoiceMode.outline => VoiceReductionMode.outline,
        LearningVoiceMode.full => VoiceReductionMode.full,
      },
    );
  }

  /// Applies stage key/voice simplification over [rawScore].
  static Score resolveStageScore(
    Score rawScore,
    LearningStage stage, {
    bool? whiteKeysOverride,
  }) {
    return ScoreSimplifier.apply(
      rawScore,
      toSimplificationOptions(stage, whiteKeysOverride: whiteKeysOverride),
    );
  }

  /// Converts a [LearningSection] into a [MeasureLoopRange].
  static MeasureLoopRange toMeasureLoopRange(LearningSection section) {
    return MeasureLoopRange(
      startMeasureIndex: section.startMeasureIndex,
      endMeasureIndex: section.endMeasureIndex,
    );
  }

  /// Converts a [PracticeEvaluationEvent] into a pure [WaitModeSample].
  static WaitModeSample toWaitModeSample(PracticeEvaluationEvent event) {
    return WaitModeSample(
      sliceOrdinal: event.sliceOrdinal,
      sliceIndex: event.sliceIndex,
      measureIndex: event.measureIndex,
      clef: event.clef,
      expectedMidiNotes: event.expectedPitches.map((n) => n.number).toSet(),
      playedMidiNotes: event.playedPitches.map((n) => n.number).toSet(),
      isMatch: event.status == ChordEvaluationStatus.completeMatch,
      isWrong: event.status == ChordEvaluationStatus.wrongNotes,
      isPartial: event.status == ChordEvaluationStatus.partialChord,
      timestampMs: event.timestampMs,
    );
  }

  /// Counts required playable slices in [section] for [handMode].
  static int countPlayableSlicesInSection(
    Score score,
    HandMode handMode,
    LearningSection section,
  ) {
    if (score.measures.isEmpty) {
      return 0;
    }
    final start = section.startMeasureIndex.clamp(0, score.measures.length - 1);
    final end = section.endMeasureIndex.clamp(start, score.measures.length - 1);
    var count = 0;
    for (var m = start; m <= end; m += 1) {
      for (final slice in score.measures[m].slices) {
        if (ScorePracticeNavigator.isPlayableSlice(slice, handMode)) {
          count += 1;
        }
      }
    }
    return count;
  }
}
