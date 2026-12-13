import 'package:piano_exercises/shared/music/score.dart';

/// Key signature adaptation mode for on-device score simplification.
enum KeySimplificationMode {
  original('Original Key', 'Original'),
  naturalKey('White Keys (C / Am)', 'C / Am');

  const KeySimplificationMode(this.label, this.shortLabel);

  final String label;
  final String shortLabel;
}

/// Polyphonic texture reduction mode for on-device score simplification.
enum VoiceReductionMode {
  full('Full Score', 'Full'),
  outline('Outline (Melody + Bass)', 'Outline'),
  melodyOnly('Melody Only', 'Melody');

  const VoiceReductionMode(this.label, this.shortLabel);

  final String label;
  final String shortLabel;
}

/// Composable on-device simplification settings applied to a [Score].
final class ScoreSimplificationOptions {
  const ScoreSimplificationOptions({
    this.keyMode = KeySimplificationMode.original,
    this.voiceMode = VoiceReductionMode.full,
  });

  static const ScoreSimplificationOptions original =
      ScoreSimplificationOptions();

  final KeySimplificationMode keyMode;
  final VoiceReductionMode voiceMode;

  bool get isIdentity =>
      keyMode == KeySimplificationMode.original &&
      voiceMode == VoiceReductionMode.full;

  /// Whether at least one transform changes [source].
  bool modifiesScore(Score source) {
    final transposes =
        keyMode == KeySimplificationMode.naturalKey &&
        source.scale.keySignature.fifths != 0;
    return transposes || voiceMode != VoiceReductionMode.full;
  }

  /// Suggested catalog arrangement label describing active transforms.
  String suggestedVariantLabel(Score source) {
    final parts = <String>[];
    if (keyMode == KeySimplificationMode.naturalKey &&
        source.scale.keySignature.fifths != 0) {
      parts.add(source.scale.mode.name == 'minor' ? 'A Minor' : 'C Major');
    }
    switch (voiceMode) {
      case VoiceReductionMode.full:
        break;
      case VoiceReductionMode.outline:
        parts.add('Outline');
      case VoiceReductionMode.melodyOnly:
        parts.add('Melody Only');
    }
    return parts.isEmpty ? 'Simplified' : parts.join(' · ');
  }

  ScoreSimplificationOptions copyWith({
    KeySimplificationMode? keyMode,
    VoiceReductionMode? voiceMode,
  }) {
    return ScoreSimplificationOptions(
      keyMode: keyMode ?? this.keyMode,
      voiceMode: voiceMode ?? this.voiceMode,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ScoreSimplificationOptions &&
            other.keyMode == keyMode &&
            other.voiceMode == voiceMode);
  }

  @override
  int get hashCode => Object.hash(keyMode, voiceMode);
}
