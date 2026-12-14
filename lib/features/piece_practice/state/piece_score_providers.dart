import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/hand_mode.dart';
import 'package:piano_exercises/features/piece_practice/domain/metronome_clock.dart';

/// Loads and parses the `.mxl`/`.musicxml` payload for a catalog [ScoreVariant].
final variantScoreProvider = FutureProvider.autoDispose
    .family<ParsedScore, ScoreVariant>((ref, variant) async {
      ref.watch(catalogMutationVersionProvider);
      final fileStore = ref.watch(scoreFileStoreProvider);
      final parser = ref.watch(scoreParserProvider);
      final bytes = await fileStore.readScoreBytes(variant.storedRelativePath);
      return parser.parseBytes(bytes, fileName: variant.fileName);
    }, retry: (_, _) => null);

/// Live [Piece] lookup syncing variant/metadata edits while a score screen is open.
final livePieceProvider = FutureProvider.autoDispose.family<Piece?, String>((
  ref,
  pieceId,
) async {
  ref.watch(catalogControllerProvider);
  return ref.watch(catalogRepositoryProvider).getPieceById(pieceId);
}, retry: (_, _) => null);

/// Coalescing window grouping near-simultaneous Note On bursts into chords.
final practiceChordWindowProvider = Provider<Duration>((ref) {
  return const Duration(milliseconds: 35);
});

/// Green confirmation hold duration before advancing to the next score slice.
final practiceSuccessHoldDurationProvider = Provider<Duration>((ref) {
  return const Duration(milliseconds: 500);
});

/// Monotonic millisecond clock used by [PiecePracticeController]; overridable in tests.
final practiceClockMsProvider = Provider<int Function()>((ref) {
  final stopwatch = Stopwatch()..start();
  return () => stopwatch.elapsedMilliseconds;
});

/// Timer tick cadence driving Tempo-Mode count-in, playhead, and metronome clicks.
final tempoPracticeTickIntervalProvider = Provider<Duration>((ref) {
  return const Duration(milliseconds: 20);
});

/// Pure-Dart woodblock PCM click synthesizer (`24000 Hz` default).
final metronomeClickSynthesizerProvider = Provider<MetronomeClickSynthesizer>((
  ref,
) {
  return const MetronomeClickSynthesizer();
});

/// Active [HandMode] for piece practice; kept separate so switching does not reset cursor.
class PracticeHandModeNotifier extends Notifier<HandMode> {
  @override
  HandMode build() => HandMode.both;

  void setMode(HandMode mode) => state = mode;
}

final practiceHandModeProvider =
    NotifierProvider.autoDispose<PracticeHandModeNotifier, HandMode>(
      PracticeHandModeNotifier.new,
    );

/// Global pause toggle for piece practice MIDI evaluation.
class PracticePausedNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void setPaused(bool paused) => state = paused;
}

final practicePausedProvider =
    NotifierProvider.autoDispose<PracticePausedNotifier, bool>(
      PracticePausedNotifier.new,
    );

/// Per-route pause toggle isolating modals/pushed routes on one [PieceScoreScreen].
class PracticeRoutePausedNotifier extends Notifier<bool> {
  PracticeRoutePausedNotifier(this.routeId);

  final int routeId;

  @override
  bool build() => false;

  void setPaused(bool paused) => state = paused;
}

final practiceRoutePausedProvider = NotifierProvider.autoDispose
    .family<PracticeRoutePausedNotifier, bool, int>(
      PracticeRoutePausedNotifier.new,
    );

/// Per-route pause toggle gating Wait-Mode evaluation while playback or Tempo-Mode runs.
class PracticePlaybackPausedNotifier extends Notifier<bool> {
  PracticePlaybackPausedNotifier(this.routeId);

  final int routeId;

  @override
  bool build() => false;

  void setPaused(bool paused) => state = paused;

  void setPausedIfMounted(bool paused) {
    if (ref.mounted) {
      state = paused;
    }
  }
}

final practicePlaybackPausedProvider = NotifierProvider.autoDispose
    .family<PracticePlaybackPausedNotifier, bool, int>(
      PracticePlaybackPausedNotifier.new,
    );

/// Mutable per-route token slot identifying which controller owns Tempo audio & Wait pause.
/// Uses a plain reference object so `ref.onDispose` can check ownership without reading provider state.
final class ActiveTempoOwnerSlot {
  Object? current;
}

final activeTempoSessionOwnerProvider = Provider.autoDispose
    .family<ActiveTempoOwnerSlot, int>(
      (ref, routeId) => ActiveTempoOwnerSlot(),
    );
