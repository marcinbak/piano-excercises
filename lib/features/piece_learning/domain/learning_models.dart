import 'package:piano_exercises/shared/music/music.dart';

export 'package:piano_exercises/features/piece_learning/domain/learning_persistence_models.dart';

/// Practice evaluation mode for a guided learning plan.
enum LearningMode {
  wait('Wait Mode'),
  tempo('Tempo Mode');

  const LearningMode(this.label);

  final String label;
}

/// Active hand isolation scope for a learning stage or override.
enum LearningHandScope {
  right('RH', 'Right Hand'),
  left('LH', 'Left Hand'),
  both('Both', 'Both Hands');

  const LearningHandScope(this.shortLabel, this.label);

  final String shortLabel;
  final String label;
}

/// Key simplification setting for a learning stage.
enum LearningKeyMode {
  original('Original Key'),
  naturalKey('White Keys (C / Am)');

  const LearningKeyMode(this.label);

  final String label;
}

/// Polyphonic texture reduction setting for a learning stage.
enum LearningVoiceMode {
  melodyOnly('Melody Only'),
  outline('Outline'),
  full('Full Score');

  const LearningVoiceMode(this.label);

  final String label;
}

/// Kind of section inside a learning stage.
enum LearningSectionKind { phrase, stitch }

/// Timing window preset pre-provisioned in schema for Phase 2 Tempo-Mode.
enum TimingTolerancePreset { relaxed, standard, strict }

/// Pure variant input consumed by [StageLadderBuilder].
final class LearningStageVariantInput {
  const LearningStageVariantInput({
    required this.variantId,
    required this.difficultyTier,
    required this.variantLabel,
    required this.score,
  });

  final String variantId;
  final int difficultyTier;
  final String variantLabel;
  final Score score;
}

/// Bounded measure section (phrase or stitched span) within a [LearningStage].
final class LearningSection {
  const LearningSection({
    required this.sectionKey,
    required this.index,
    required this.startMeasureIndex,
    required this.endMeasureIndex,
    required this.startMeasureNumber,
    required this.endMeasureNumber,
    required this.kind,
    required this.label,
  }) : assert(startMeasureIndex >= 0 && startMeasureIndex <= endMeasureIndex);

  final String sectionKey;
  final int index;
  final int startMeasureIndex;
  final int endMeasureIndex;
  final int startMeasureNumber;
  final int endMeasureNumber;
  final LearningSectionKind kind;
  final String label;

  int get measureCount => endMeasureIndex - startMeasureIndex + 1;

  String get barRangeLabel => startMeasureNumber == endMeasureNumber
      ? 'Bar $startMeasureNumber'
      : 'Bars $startMeasureNumber\u2013$endMeasureNumber';

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is LearningSection &&
            other.sectionKey == sectionKey &&
            other.index == index &&
            other.startMeasureIndex == startMeasureIndex &&
            other.endMeasureIndex == endMeasureIndex &&
            other.startMeasureNumber == startMeasureNumber &&
            other.endMeasureNumber == endMeasureNumber &&
            other.kind == kind &&
            other.label == label);
  }

  @override
  int get hashCode => Object.hash(
    sectionKey,
    index,
    startMeasureIndex,
    endMeasureIndex,
    startMeasureNumber,
    endMeasureNumber,
    kind,
    label,
  );
}

/// Deterministic progressive stage in a piece's learning ladder.
final class LearningStage {
  LearningStage({
    required this.stageKey,
    required this.orderIndex,
    required this.variantId,
    required this.variantTier,
    required this.variantLabel,
    required this.keyMode,
    required this.voiceMode,
    required this.handScope,
    required this.title,
    required this.subtitle,
    required List<LearningSection> sections,
  }) : sections = List<LearningSection>.unmodifiable(sections);

  final String stageKey;
  final int orderIndex;
  final String variantId;
  final int variantTier;
  final String variantLabel;
  final LearningKeyMode keyMode;
  final LearningVoiceMode voiceMode;
  final LearningHandScope handScope;
  final String title;
  final String subtitle;
  final List<LearningSection> sections;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is LearningStage &&
            other.stageKey == stageKey &&
            other.orderIndex == orderIndex &&
            other.variantId == variantId &&
            other.variantTier == variantTier &&
            other.variantLabel == variantLabel &&
            other.keyMode == keyMode &&
            other.voiceMode == voiceMode &&
            other.handScope == handScope &&
            other.title == title &&
            other.subtitle == subtitle &&
            _listsEqual(other.sections, sections));
  }

  @override
  int get hashCode => Object.hash(
    stageKey,
    orderIndex,
    variantId,
    variantTier,
    variantLabel,
    keyMode,
    voiceMode,
    handScope,
    title,
    subtitle,
    Object.hashAll(sections),
  );
}

bool _listsEqual<T>(List<T> a, List<T> b) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i += 1) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
