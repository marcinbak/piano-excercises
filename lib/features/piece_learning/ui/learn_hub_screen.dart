import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_learning/domain/learning_models.dart';
import 'package:piano_exercises/features/piece_learning/state/learning_providers.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_hub_cards.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_hub_formatters.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_hub_states.dart';
import 'package:piano_exercises/features/piece_learning/ui/learn_piece_picker_sheet.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Top-level Learn tab hub displaying active guided learning plans, empty/loading/error states.
class LearnHubScreen extends ConsumerStatefulWidget {
  const LearnHubScreen({
    super.key,
    required this.onOpenPieceLearning,
    required this.onOpenLibrary,
    this.appBarActions = const <Widget>[],
  });

  final ValueChanged<Piece> onOpenPieceLearning;
  final VoidCallback onOpenLibrary;
  final List<Widget> appBarActions;

  @override
  ConsumerState<LearnHubScreen> createState() => _LearnHubScreenState();
}

class _LearnHubScreenState extends ConsumerState<LearnHubScreen> {
  bool _isOpening = false;

  @override
  Widget build(BuildContext context) {
    final plansAsync = ref.watch(learningPlansProvider);
    final piecesAsync = ref.watch(unfilteredCatalogPiecesProvider);
    final hasPlans = (plansAsync.value ?? const []).isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Learn'),
        actions: <Widget>[
          if (hasPlans)
            IconButton(
              key: const ValueKey<String>('learn-add-piece-button'),
              tooltip: 'Learn a Piece',
              icon: const Icon(Icons.add_rounded),
              onPressed: _isOpening
                  ? null
                  : () => unawaited(_pickAndOpenPiece()),
            ),
          ...widget.appBarActions,
        ],
      ),
      body: SafeArea(child: _buildBody(plansAsync, piecesAsync)),
    );
  }

  Widget _buildBody(
    AsyncValue<List<LearningPlanSnapshot>> plansAsync,
    AsyncValue<List<Piece>> piecesAsync,
  ) {
    if (plansAsync.hasError) {
      return LearnErrorState(
        error: plansAsync.error!,
        onRetry: () =>
            unawaited(ref.read(learningPlansProvider.notifier).refresh()),
      );
    }
    if (plansAsync.isLoading && !plansAsync.hasValue) {
      return const LearnLoadingSkeleton();
    }
    if (piecesAsync.hasError) {
      return LearnErrorState(
        error: piecesAsync.error!,
        onRetry: () => ref.invalidate(unfilteredCatalogPiecesProvider),
      );
    }
    if (piecesAsync.isLoading && !piecesAsync.hasValue) {
      return const LearnLoadingSkeleton();
    }

    final plans = plansAsync.value ?? const <LearningPlanSnapshot>[];
    final pieces = piecesAsync.value ?? const <Piece>[];
    if (plans.isEmpty) {
      return LearnEmptyState(
        hasLibraryPieces: pieces.isNotEmpty,
        isBusy: _isOpening,
        onAction: pieces.isNotEmpty
            ? () => unawaited(_pickAndOpenPiece())
            : widget.onOpenLibrary,
      );
    }

    return _buildPlansList(plans, pieces);
  }

  Widget _buildPlansList(List<LearningPlanSnapshot> plans, List<Piece> pieces) {
    final piecesById = <String, Piece>{
      for (final piece in pieces) piece.id: piece,
    };
    final heroSnapshot = plans.first;
    final heroPiece = piecesById[heroSnapshot.plan.pieceId];

    return ListView(
      key: const ValueKey<String>('learn-hub-list'),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      children: <Widget>[
        if (heroPiece != null)
          ContinueLearningHeroCard(
            snapshot: heroSnapshot,
            piece: heroPiece,
            enabled: !_isOpening,
            onContinue: () => _openPiece(heroPiece),
          )
        else
          MissingLearnedPieceCard(
            pieceId: heroSnapshot.plan.pieceId,
            onRemove: () => unawaited(
              ref
                  .read(learningPlansProvider.notifier)
                  .deletePlan(heroSnapshot.plan.pieceId),
            ),
          ),
        const SizedBox(height: AppSpacing.xl),
        const LearnSectionHeading(title: 'Active Pieces'),
        const SizedBox(height: AppSpacing.sm),
        for (final snapshot in plans)
          if (piecesById[snapshot.plan.pieceId] case final piece?)
            ActiveLearningPieceCard(
              snapshot: snapshot,
              piece: piece,
              enabled: !_isOpening,
              onOpen: () => _openPiece(piece),
              onReset: () => unawaited(_confirmReset(piece)),
              onRemove: () => unawaited(
                ref.read(learningPlansProvider.notifier).deletePlan(piece.id),
              ),
            )
          else
            MissingLearnedPieceCard(
              pieceId: snapshot.plan.pieceId,
              onRemove: () => unawaited(
                ref
                    .read(learningPlansProvider.notifier)
                    .deletePlan(snapshot.plan.pieceId),
              ),
            ),
      ],
    );
  }

  Future<void> _pickAndOpenPiece() async {
    if (_isOpening) {
      return;
    }
    setState(() => _isOpening = true);
    try {
      final piece = await LearnPiecePickerSheet.show(context);
      if (!mounted || piece == null) {
        return;
      }
      widget.onOpenPieceLearning(piece);
    } finally {
      if (mounted) {
        setState(() => _isOpening = false);
      }
    }
  }

  void _openPiece(Piece piece) {
    if (_isOpening) {
      return;
    }
    widget.onOpenPieceLearning(piece);
  }

  Future<void> _confirmReset(Piece piece) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Reset Piece Progress?'),
        content: Text(
          'Clear all mastered sections and coaching logs for "${piece.title}"?',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await ref
          .read(learningPlansProvider.notifier)
          .resetPieceProgress(piece.id);
    }
  }
}
