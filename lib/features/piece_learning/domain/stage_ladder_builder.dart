import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/domain/phrase_chunker.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Deterministic stage ladder generator combining variants, simplification modes, and hand scopes.
abstract final class StageLadderBuilder {
  /// Builds an ordered, non-redundant stage ladder across [variants].
  static List<LearningStage> build(List<LearningStageVariantInput> variants) {
    if (variants.isEmpty) {
      return const <LearningStage>[];
    }
    final sortedVariants = List<LearningStageVariantInput>.of(variants)
      ..sort((a, b) {
        final tierCmp = a.difficultyTier.compareTo(b.difficultyTier);
        if (tierCmp != 0) {
          return tierCmp;
        }
        return a.variantId.compareTo(b.variantId);
      });

    final stages = <LearningStage>[];
    for (final variant in sortedVariants) {
      _appendStagesForVariant(variant, stages);
    }
    return List<LearningStage>.unmodifiable(stages);
  }

  /// Generates a deterministic storage key for one stage configuration.
  static String buildStageKey({
    required String variantId,
    required LearningKeyMode keyMode,
    required LearningVoiceMode voiceMode,
    required LearningHandScope handScope,
  }) {
    return 'v:$variantId|k:${keyMode.name}|v:${voiceMode.name}|h:${handScope.name}';
  }

  /// Finds the best matching stage when a previous stage or variant was edited/deleted.
  static LearningStage? reanchorStage({
    String? previousStageKey,
    String? previousVariantId,
    required List<LearningStage> stages,
  }) {
    if (stages.isEmpty) {
      return null;
    }
    if (previousStageKey != null) {
      for (final stage in stages) {
        if (stage.stageKey == previousStageKey) {
          return stage;
        }
      }
    }
    if (previousVariantId != null) {
      for (final stage in stages) {
        if (stage.variantId == previousVariantId) {
          return stage;
        }
      }
    }
    return stages.first;
  }

  static void _appendStagesForVariant(
    LearningStageVariantInput variant,
    List<LearningStage> out,
  ) {
    final score = variant.score;
    if (score.measures.isEmpty) {
      return;
    }
    final basePhrases = PhraseChunker.chunkMeasures(
      score.measures,
      includeStitches: false,
    );
    final seenSignatures = <String>{};
    for (final spec in _candidateStageSpecs(score)) {
      if (!seenSignatures.add(_playableSignature(score, spec))) {
        continue;
      }
      out.add(
        _buildStageFromSpec(
          variant: variant,
          spec: spec,
          basePhrases: basePhrases,
          orderIndex: out.length,
        ),
      );
    }
  }

  static List<_StageSpec> _candidateStageSpecs(Score score) {
    final hasTreble = score.slices.any((s) => s.requiredTrebleNotes.isNotEmpty);
    final hasBass = score.slices.any((s) => s.requiredBassNotes.isNotEmpty);
    final hasTrebleChords = score.slices.any((s) => s.trebleNotes.length > 1);
    final hasBassChords = score.slices.any((s) => s.bassNotes.length > 1);
    final needsWhiteKeys = score.scale.keySignature.fifths != 0;

    return <_StageSpec>[
      if (needsWhiteKeys && (hasTreble || hasBass))
        _StageSpec(
          keyMode: LearningKeyMode.naturalKey,
          voiceMode: hasTreble
              ? (hasBass || hasTrebleChords
                    ? LearningVoiceMode.melodyOnly
                    : LearningVoiceMode.full)
              : LearningVoiceMode.full,
          handScope: hasTreble
              ? LearningHandScope.right
              : LearningHandScope.left,
        ),
      if (hasTreble && (hasBass || hasTrebleChords))
        const _StageSpec(
          keyMode: LearningKeyMode.original,
          voiceMode: LearningVoiceMode.melodyOnly,
          handScope: LearningHandScope.right,
        ),
      if (hasTreble && hasBass && (hasTrebleChords || hasBassChords))
        const _StageSpec(
          keyMode: LearningKeyMode.original,
          voiceMode: LearningVoiceMode.outline,
          handScope: LearningHandScope.both,
        ),
      if (hasTreble && (hasTrebleChords || !hasBass))
        const _StageSpec(
          keyMode: LearningKeyMode.original,
          voiceMode: LearningVoiceMode.full,
          handScope: LearningHandScope.right,
        ),
      if (hasBass)
        const _StageSpec(
          keyMode: LearningKeyMode.original,
          voiceMode: LearningVoiceMode.full,
          handScope: LearningHandScope.left,
        ),
      if ((hasTreble && hasBass) || (!hasTreble && !hasBass))
        const _StageSpec(
          keyMode: LearningKeyMode.original,
          voiceMode: LearningVoiceMode.full,
          handScope: LearningHandScope.both,
        ),
    ];
  }

  static LearningStage _buildStageFromSpec({
    required LearningStageVariantInput variant,
    required _StageSpec spec,
    required List<LearningSection> basePhrases,
    required int orderIndex,
  }) {
    final score = variant.score;
    final playablePhrases = _filterPlayablePhrases(
      score,
      basePhrases,
      spec.handScope,
    );
    final effectivePhrases = playablePhrases.isEmpty
        ? basePhrases
        : playablePhrases;
    final sections = PhraseChunker.buildStitchedSections(
      effectivePhrases,
      measures: score.measures,
    );
    return LearningStage(
      stageKey: buildStageKey(
        variantId: variant.variantId,
        keyMode: spec.keyMode,
        voiceMode: spec.voiceMode,
        handScope: spec.handScope,
      ),
      orderIndex: orderIndex,
      variantId: variant.variantId,
      variantTier: variant.difficultyTier,
      variantLabel: variant.variantLabel,
      keyMode: spec.keyMode,
      voiceMode: spec.voiceMode,
      handScope: spec.handScope,
      title: _formatStageTitle(spec),
      subtitle: 'Tier ${variant.difficultyTier} \u00b7 ${variant.variantLabel}',
      sections: sections,
    );
  }

  static List<LearningSection> _filterPlayablePhrases(
    Score score,
    List<LearningSection> phrases,
    LearningHandScope handScope,
  ) {
    return <LearningSection>[
      for (final phrase in phrases)
        if (_phraseHasPlayableNotes(score, phrase, handScope)) phrase,
    ];
  }

  static bool _phraseHasPlayableNotes(
    Score score,
    LearningSection phrase,
    LearningHandScope handScope,
  ) {
    for (
      var m = phrase.startMeasureIndex;
      m <= phrase.endMeasureIndex;
      m += 1
    ) {
      if (m < 0 || m >= score.measures.length) {
        continue;
      }
      for (final slice in score.measures[m].slices) {
        final playable = switch (handScope) {
          LearningHandScope.right => slice.requiredTrebleNotes.isNotEmpty,
          LearningHandScope.left => slice.requiredBassNotes.isNotEmpty,
          LearningHandScope.both => slice.requiresAnyAttack,
        };
        if (playable) {
          return true;
        }
      }
    }
    return false;
  }

  static String _playableSignature(Score score, _StageSpec spec) {
    final buf = StringBuffer('${spec.keyMode.name}|');
    for (final slice in score.slices) {
      final pitches = <int>[];
      final includeTreble = spec.handScope != LearningHandScope.left;
      final includeBass =
          spec.handScope != LearningHandScope.right &&
          spec.voiceMode != LearningVoiceMode.melodyOnly;
      if (includeTreble && slice.trebleNotes.isNotEmpty) {
        if (spec.voiceMode == LearningVoiceMode.full) {
          pitches.addAll(
            slice.requiredTrebleNotes.map((n) => n.midiNote.number),
          );
        } else {
          final top = slice.trebleNotes.reduce(
            (a, b) => a.midiNote.number >= b.midiNote.number ? a : b,
          );
          if (top.requiresAttack) {
            pitches.add(top.midiNote.number);
          }
        }
      }
      if (includeBass && slice.bassNotes.isNotEmpty) {
        if (spec.voiceMode == LearningVoiceMode.full) {
          pitches.addAll(
            slice.requiredBassNotes.map((n) => n.midiNote.number + 1000),
          );
        } else {
          final bottom = slice.bassNotes.reduce(
            (a, b) => a.midiNote.number <= b.midiNote.number ? a : b,
          );
          if (bottom.requiresAttack) {
            pitches.add(bottom.midiNote.number + 1000);
          }
        }
      }
      if (pitches.isNotEmpty) {
        pitches.sort();
        buf
          ..write(slice.sliceIndex)
          ..write(':')
          ..write(pitches.join(','))
          ..write(';');
      }
    }
    return buf.toString();
  }

  static String _formatStageTitle(_StageSpec spec) {
    final parts = <String>[
      if (spec.keyMode == LearningKeyMode.naturalKey) 'White Keys',
      switch (spec.voiceMode) {
        LearningVoiceMode.melodyOnly => 'Melody',
        LearningVoiceMode.outline => 'Outline',
        LearningVoiceMode.full => 'Full',
      },
      spec.handScope.shortLabel,
    ];
    return parts.join(' \u00b7 ');
  }
}

final class _StageSpec {
  const _StageSpec({
    required this.keyMode,
    required this.voiceMode,
    required this.handScope,
  });

  final LearningKeyMode keyMode;
  final LearningVoiceMode voiceMode;
  final LearningHandScope handScope;
}
