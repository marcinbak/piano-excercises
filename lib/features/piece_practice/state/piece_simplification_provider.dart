import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';

/// Per-route on-device simplification options for a single [PieceScoreScreen].
class PracticeSimplificationNotifier
    extends Notifier<ScoreSimplificationOptions> {
  PracticeSimplificationNotifier(this.routeId);

  final int routeId;

  @override
  ScoreSimplificationOptions build() => ScoreSimplificationOptions.original;

  void setOptions(ScoreSimplificationOptions options) => state = options;

  void reset() => state = ScoreSimplificationOptions.original;
}

final practiceSimplificationProvider = NotifierProvider.autoDispose
    .family<PracticeSimplificationNotifier, ScoreSimplificationOptions, int>(
      PracticeSimplificationNotifier.new,
    );
