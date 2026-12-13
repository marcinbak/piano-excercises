import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Modal bottom sheet allowing the user to pick any Library piece for guided learning.
class LearnPiecePickerSheet extends ConsumerStatefulWidget {
  const LearnPiecePickerSheet({super.key});

  /// Presents the sheet and resolves to the chosen [Piece], or `null` when dismissed.
  static Future<Piece?> show(BuildContext context) {
    return showModalBottomSheet<Piece>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const LearnPiecePickerSheet(),
    );
  }

  @override
  ConsumerState<LearnPiecePickerSheet> createState() =>
      _LearnPiecePickerSheetState();
}

class _LearnPiecePickerSheetState extends ConsumerState<LearnPiecePickerSheet> {
  bool _picked = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final piecesAsync = ref.watch(unfilteredCatalogPiecesProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.72,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('Choose Piece to Learn', style: textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Pick a Library score to generate progressive stages and 4-bar coaching.',
                style: textTheme.bodySmall?.copyWith(color: tokens.textMuted),
              ),
              const SizedBox(height: AppSpacing.md),
              Flexible(
                child: piecesAsync.when(
                  loading: () => const SizedBox(
                    height: 160,
                    child: Center(
                      child: LinearProgressIndicator(
                        key: ValueKey<String>('learn-picker-loading'),
                      ),
                    ),
                  ),
                  error: (error, _) => Container(
                    key: const ValueKey<String>('learn-picker-error'),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    decoration: BoxDecoration(
                      color: tokens.error.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadii.control),
                      border: Border.all(color: tokens.error),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          'Could not load Library pieces: $error',
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.error,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        OutlinedButton(
                          onPressed: () =>
                              ref.invalidate(unfilteredCatalogPiecesProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                  data: (pieces) {
                    if (pieces.isEmpty) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xxl,
                        ),
                        child: Text(
                          'Your Library has no imported scores yet.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: tokens.textMuted,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      );
                    }
                    return ListView.separated(
                      key: const ValueKey<String>('learn-picker-list'),
                      shrinkWrap: true,
                      itemCount: pieces.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.sm),
                      itemBuilder: (context, index) {
                        final piece = pieces[index];
                        return _PickerPieceTile(
                          piece: piece,
                          onTap: () {
                            if (_picked) {
                              return;
                            }
                            _picked = true;
                            Navigator.of(context).pop(piece);
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerPieceTile extends StatelessWidget {
  const _PickerPieceTile({required this.piece, required this.onTap});

  final Piece piece;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final subtitleParts = <String>[
      if (piece.artist.isNotEmpty) piece.artist,
      piece.scale.label,
      piece.difficultySummary,
    ];
    return Material(
      color: tokens.elevated,
      borderRadius: BorderRadius.circular(AppRadii.control),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey<String>('learn-picker-piece-${piece.id}'),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(
              color: tokens.borderSubtle.withValues(alpha: 0.32),
            ),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      piece.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium?.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' \u00b7 '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: tokens.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Icon(Icons.chevron_right_rounded, color: tokens.accentPrimary),
            ],
          ),
        ),
      ),
    );
  }
}
