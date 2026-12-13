import 'package:piano_exercises/shared/music/score.dart';
import 'package:piano_exercises/shared/music/score_simplification.dart';
import 'package:piano_exercises/shared/music/score_transposer.dart';
import 'package:piano_exercises/shared/music/score_voice_reducer.dart';

/// Composes on-device key transposition and polyphonic voice reduction over [Score].
abstract final class ScoreSimplifier {
  /// Returns a transformed [Score] for [options], or [source] directly when unchanged.
  static Score apply(Score source, ScoreSimplificationOptions options) {
    if (!options.modifiesScore(source)) {
      return source;
    }
    var result = source;
    if (options.keyMode == KeySimplificationMode.naturalKey) {
      result = ScoreTransposer.transposeToNaturalKey(result);
    }
    if (options.voiceMode != VoiceReductionMode.full) {
      result = ScoreVoiceReducer.reduce(result, options.voiceMode);
    }
    return result;
  }
}
