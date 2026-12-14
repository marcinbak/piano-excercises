import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplifier.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_practice_controller.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_score_providers.dart';
import 'package:piano_exercises/features/piece_practice/state/piece_simplification_provider.dart';
import 'package:piano_exercises/features/piece_practice/state/practice_session_state.dart';
import 'package:piano_exercises/features/piece_practice/state/tempo_practice_controller.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_score_playback_controls.dart';
import 'package:piano_exercises/features/piece_practice/ui/piece_simplify_sheet.dart';
import 'package:piano_exercises/features/score_playback/score_playback.dart';
import 'package:piano_exercises/shared/music/music.dart';

/// Coordinates modal pause gating and sheet/editor flows for `PieceScoreScreen`.
final class PieceScoreSheetActions {
  PieceScoreSheetActions({required this.routeId, required this.playbackId});

  final int routeId;
  final ScorePlaybackSessionId playbackId;

  int _modalPauseDepth = 0;
  bool _wasExternallyPausedBeforeModal = false;
  bool _isOpeningLoopSheet = false;
  bool _isOpeningSimplifySheet = false;
  bool _isOpeningEditor = false;

  /// Pauses score playback and practice evaluation before opening a modal/route.
  void pauseBeforeModal(WidgetRef ref) {
    ref.read(scorePlaybackControllerProvider(playbackId).notifier).stop();
    if (_modalPauseDepth == 0) {
      _wasExternallyPausedBeforeModal = ref.read(
        practiceRoutePausedProvider(routeId),
      );
      ref.read(practiceRoutePausedProvider(routeId).notifier).setPaused(true);
    }
    _modalPauseDepth += 1;
  }

  /// Restores practice evaluation after a modal/route closes if not externally paused.
  void restoreAfterModal(WidgetRef ref, {required bool isMounted}) {
    if (_modalPauseDepth > 0) {
      _modalPauseDepth -= 1;
    }
    if (!isMounted || _modalPauseDepth > 0 || _wasExternallyPausedBeforeModal) {
      return;
    }
    ref.read(practiceRoutePausedProvider(routeId).notifier).setPaused(false);
  }

  /// Opens [MeasureLoopSheet] once per tap and applies or clears the loop range.
  Future<void> openLoopSheet({
    required BuildContext context,
    required WidgetRef ref,
    required Score score,
    required PracticeSessionState sessionState,
    required PiecePracticeController controller,
    TempoPracticeController? tempoController,
    required bool Function() isMounted,
  }) async {
    if (_isOpeningLoopSheet) {
      return;
    }
    _isOpeningLoopSheet = true;
    try {
      await presentPieceMeasureLoopSheet(
        context: context,
        score: score,
        sessionState: sessionState,
        controller: controller,
        tempoController: tempoController,
        onBeforeModal: () => pauseBeforeModal(ref),
        onAfterModal: () => restoreAfterModal(ref, isMounted: isMounted()),
      );
    } finally {
      _isOpeningLoopSheet = false;
    }
  }

  /// Opens [PieceSimplifySheet] and applies temporary options or saves a variant.
  Future<void> openSimplifySheet({
    required BuildContext context,
    required WidgetRef ref,
    required Piece piece,
    required ScoreVariant variant,
    required Score sourceScore,
    required bool canSaveVariant,
    required bool Function() isMounted,
    required ValueChanged<ScoreVariant> onVariantSaved,
  }) async {
    if (_isOpeningSimplifySheet) {
      return;
    }
    _isOpeningSimplifySheet = true;
    pauseBeforeModal(ref);
    try {
      final result = await PieceSimplifySheet.show(
        context,
        sourceScore: sourceScore,
        sourceVariant: variant,
        initialOptions: ref.read(practiceSimplificationProvider(routeId)),
        canSaveVariant: canSaveVariant,
      );
      if (!isMounted() || result == null) {
        return;
      }
      switch (result) {
        case PieceSimplifyApply(:final options):
          ref.read(scorePlaybackControllerProvider(playbackId).notifier).stop();
          ref
              .read(practiceSimplificationProvider(routeId).notifier)
              .setOptions(options);
        case PieceSimplifySaveVariant(
          :final options,
          :final difficultyTier,
          :final label,
        ):
          if (!context.mounted) {
            return;
          }
          await _saveSimplifiedVariant(
            context: context,
            ref: ref,
            piece: piece,
            sourceScore: sourceScore,
            options: options,
            difficultyTier: difficultyTier,
            label: label,
            isMounted: isMounted,
            onVariantSaved: onVariantSaved,
          );
      }
    } finally {
      _isOpeningSimplifySheet = false;
      restoreAfterModal(ref, isMounted: isMounted());
    }
  }

  Future<void> _saveSimplifiedVariant({
    required BuildContext context,
    required WidgetRef ref,
    required Piece piece,
    required Score sourceScore,
    required ScoreSimplificationOptions options,
    required DifficultyTier difficultyTier,
    required String label,
    required bool Function() isMounted,
    required ValueChanged<ScoreVariant> onVariantSaved,
  }) async {
    final simplified = ScoreSimplifier.apply(sourceScore, options);
    final existingIds = piece.variants.map((v) => v.id).toSet();
    final updated = await ref
        .read(catalogControllerProvider.notifier)
        .saveScoreAsVariant(
          pieceId: piece.id,
          score: simplified,
          difficultyTier: difficultyTier,
          variantLabel: label,
        );
    if (!isMounted() || !context.mounted) {
      return;
    }
    if (updated == null) {
      final message =
          ref.read(catalogErrorProvider) ?? 'Could not save arrangement.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    Piece? refreshedPiece;
    try {
      refreshedPiece = await ref.refresh(livePieceProvider(piece.id).future);
    } catch (_) {
      if (!isMounted()) {
        return;
      }
      refreshedPiece = updated;
    }
    if (!isMounted() || !context.mounted) {
      return;
    }
    ScoreVariant? saved;
    for (final candidate in (refreshedPiece ?? updated).variants) {
      if (!existingIds.contains(candidate.id)) {
        saved = candidate;
        break;
      }
    }
    ref.read(scorePlaybackControllerProvider(playbackId).notifier).stop();
    ref.read(practiceSimplificationProvider(routeId).notifier).reset();
    if (saved != null) {
      onVariantSaved(saved);
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved "$label"')));
  }

  /// Opens the arrangement editor with modal pause/resume guarding.
  Future<void> openEditor({
    required WidgetRef ref,
    required Piece piece,
    required ScoreVariant variant,
    required Future<void> Function(Piece piece, ScoreVariant variant)
    onEditVariant,
    required bool Function() isMounted,
  }) async {
    if (_isOpeningEditor) {
      return;
    }
    _isOpeningEditor = true;
    pauseBeforeModal(ref);
    try {
      await onEditVariant(piece, variant);
    } finally {
      _isOpeningEditor = false;
      restoreAfterModal(ref, isMounted: isMounted());
    }
  }
}
