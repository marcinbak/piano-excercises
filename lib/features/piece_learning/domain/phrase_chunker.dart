import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Pure-Dart phrase chunker grouping measures into 4-bar / double-barline sections and stitches.
abstract final class PhraseChunker {
  static const int defaultPhraseBars = 4;

  /// Chunks [measures] into phrase sections and progressive stitch spans.
  static List<LearningSection> chunkMeasures(
    List<ScoreMeasure> measures, {
    int phraseLength = defaultPhraseBars,
    bool includeStitches = true,
  }) {
    if (measures.isEmpty) {
      return const <LearningSection>[];
    }
    final safeLength = phraseLength < 1 ? defaultPhraseBars : phraseLength;
    final phrases = _splitPhrases(measures, safeLength);
    if (!includeStitches || phrases.length <= 1) {
      return List<LearningSection>.unmodifiable(phrases);
    }
    return buildStitchedSections(phrases, measures: measures);
  }

  /// Combines pre-filtered playable [phrases] into a progressive binary stitch ladder.
  static List<LearningSection> buildStitchedSections(
    List<LearningSection> phrases, {
    required List<ScoreMeasure> measures,
  }) {
    if (phrases.isEmpty) {
      return const <LearningSection>[];
    }
    if (phrases.length == 1) {
      return List<LearningSection>.unmodifiable(<LearningSection>[
        _reindexed(phrases.first, 0),
      ]);
    }
    final ordered = <LearningSection>[];
    final seenKeys = <String>{};
    void addUnique(LearningSection section) {
      if (seenKeys.add(section.sectionKey)) {
        ordered.add(section);
      }
    }

    _emitStitchTree(phrases, measures, addUnique);
    return List<LearningSection>.unmodifiable(<LearningSection>[
      for (var i = 0; i < ordered.length; i += 1) _reindexed(ordered[i], i),
    ]);
  }

  /// Resolves a valid section inside [sections] after score variant edits or deletions.
  static LearningSection? reanchorSection({
    String? previousSectionKey,
    int? previousStartMeasure,
    int? previousEndMeasure,
    required List<LearningSection> sections,
    required int measureCount,
  }) {
    if (sections.isEmpty || measureCount <= 0) {
      return null;
    }
    if (previousSectionKey != null) {
      for (final section in sections) {
        if (section.sectionKey == previousSectionKey) {
          return section;
        }
      }
    }
    if (previousStartMeasure != null) {
      final clamped = clampBounds(
        previousStartMeasure,
        previousEndMeasure ?? previousStartMeasure,
        measureCount,
      );
      if (clamped != null) {
        for (final section in sections) {
          if (section.kind == LearningSectionKind.phrase &&
              clamped.$1 >= section.startMeasureIndex &&
              clamped.$1 <= section.endMeasureIndex) {
            return section;
          }
        }
      }
    }
    return sections.first;
  }

  /// Clamps a 0-based inclusive range into `0 .. measureCount - 1`.
  static (int start, int end)? clampBounds(
    int startMeasureIndex,
    int endMeasureIndex,
    int measureCount,
  ) {
    if (measureCount <= 0) {
      return null;
    }
    final start = startMeasureIndex.clamp(0, measureCount - 1);
    final rawEnd = endMeasureIndex < start ? start : endMeasureIndex;
    final end = rawEnd.clamp(start, measureCount - 1);
    return (start, end);
  }

  static List<LearningSection> _splitPhrases(
    List<ScoreMeasure> measures,
    int phraseLength,
  ) {
    final total = measures.length;
    if (total <= 3) {
      return <LearningSection>[
        _buildSection(
          index: 0,
          startIndex: 0,
          endIndex: total - 1,
          measures: measures,
          kind: LearningSectionKind.phrase,
        ),
      ];
    }

    final phrases = <LearningSection>[];
    var phraseStart = 0;
    for (var i = 0; i < total; i += 1) {
      final currentLen = i - phraseStart + 1;
      final endsPhrase =
          measures[i].endsWithDoubleBarline ||
          currentLen >= phraseLength ||
          i == total - 1;
      if (endsPhrase) {
        phrases.add(
          _buildSection(
            index: phrases.length,
            startIndex: phraseStart,
            endIndex: i,
            measures: measures,
            kind: LearningSectionKind.phrase,
          ),
        );
        phraseStart = i + 1;
      }
    }
    return phrases;
  }

  static void _emitStitchTree(
    List<LearningSection> phrases,
    List<ScoreMeasure> measures,
    void Function(LearningSection) emit,
  ) {
    if (phrases.length == 1) {
      emit(phrases.first);
      return;
    }
    final split = _largestPowerOfTwoLessThan(phrases.length);
    final left = phrases.sublist(0, split);
    final right = phrases.sublist(split);
    _emitStitchTree(left, measures, emit);
    _emitStitchTree(right, measures, emit);
    emit(
      _buildSection(
        index: 0,
        startIndex: phrases.first.startMeasureIndex,
        endIndex: phrases.last.endMeasureIndex,
        measures: measures,
        kind: LearningSectionKind.stitch,
      ),
    );
  }

  static int _largestPowerOfTwoLessThan(int value) {
    var power = 1;
    while ((power << 1) < value) {
      power <<= 1;
    }
    return power;
  }

  static LearningSection _buildSection({
    required int index,
    required int startIndex,
    required int endIndex,
    required List<ScoreMeasure> measures,
    required LearningSectionKind kind,
  }) {
    final startNum = _displayMeasureNumber(measures, startIndex);
    final endNum = _displayMeasureNumber(measures, endIndex);
    final prefix = kind == LearningSectionKind.phrase ? 'p' : 's';
    final label = kind == LearningSectionKind.stitch
        ? 'Stitch $startNum\u2013$endNum'
        : (startNum == endNum
              ? 'Bar $startNum'
              : 'Bars $startNum\u2013$endNum');
    return LearningSection(
      sectionKey: '${prefix}_${startIndex}_$endIndex',
      index: index,
      startMeasureIndex: startIndex,
      endMeasureIndex: endIndex,
      startMeasureNumber: startNum,
      endMeasureNumber: endNum,
      kind: kind,
      label: label,
    );
  }

  static int _displayMeasureNumber(List<ScoreMeasure> measures, int index) {
    final written = measures[index].measureNumber;
    return written > 0 ? written : index + 1;
  }

  static LearningSection _reindexed(LearningSection section, int index) {
    return LearningSection(
      sectionKey: section.sectionKey,
      index: index,
      startMeasureIndex: section.startMeasureIndex,
      endMeasureIndex: section.endMeasureIndex,
      startMeasureNumber: section.startMeasureNumber,
      endMeasureNumber: section.endMeasureNumber,
      kind: section.kind,
      label: section.label,
    );
  }
}
