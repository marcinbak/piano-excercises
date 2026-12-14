import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Modal bottom sheet allowing the user to pick any Library piece for guided learning.
class LearnPiecePickerSheet extends ConsumerStatefulWidget {
  const LearnPiecePickerSheet({super.key});

  static const int maxSearchLength = 120;

  /// Presents the sheet and resolves to the chosen [Piece], or `null` when dismissed.
  static Future<Piece?> show(BuildContext context) {
    return showModalBottomSheet<Piece>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const LearnPiecePickerSheet(),
    );
  }

  @override
  ConsumerState<LearnPiecePickerSheet> createState() =>
      _LearnPiecePickerSheetState();
}

final class _IndexedPiece {
  const _IndexedPiece(this.piece, this.docTokens);

  final Piece piece;
  final List<String> docTokens;
}

class _LearnPiecePickerSheetState extends ConsumerState<LearnPiecePickerSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _searchText = '';
  bool _picked = false;
  List<Piece>? _cachedPieces;
  List<_IndexedPiece> _indexedPieces = const <_IndexedPiece>[];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchText = '');
  }

  List<Piece> _filterPieces(List<Piece> pieces) {
    final queryTokens = CatalogSearchNormalizer.tokenize(_searchText);
    if (queryTokens.isEmpty) {
      return pieces;
    }
    if (!identical(_cachedPieces, pieces)) {
      _cachedPieces = pieces;
      _indexedPieces = pieces
          .map(
            (piece) => _IndexedPiece(
              piece,
              CatalogSearchNormalizer.buildDocumentIndex(
                title: piece.title,
                artist: piece.artist,
                scale: piece.scale,
                fileNames: piece.variants.map((v) => v.fileName),
              ).split(' '),
            ),
          )
          .toList(growable: false);
    }
    return _indexedPieces
        .where(
          (entry) => queryTokens.every(
            (q) => entry.docTokens.any((docToken) => docToken.startsWith(q)),
          ),
        )
        .map((entry) => entry.piece)
        .toList(growable: false);
  }

  void _selectPiece(Piece piece) {
    if (_picked) {
      return;
    }
    _picked = true;
    Navigator.of(context).pop(piece);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    final piecesAsync = ref.watch(unfilteredCatalogPiecesProvider);
    final media = MediaQuery.of(context);
    final bottomInset = media.viewInsets.bottom;
    final availableHeight =
        (media.size.height - media.padding.top - bottomInset).clamp(
          0.0,
          media.size.height * 0.8,
        );

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: availableHeight),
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
                    error: (error, _) => SingleChildScrollView(
                      child: _PickerErrorCard(
                        error: error,
                        onRetry: () =>
                            ref.invalidate(unfilteredCatalogPiecesProvider),
                      ),
                    ),
                    data: (pieces) {
                      if (pieces.isEmpty) {
                        return SingleChildScrollView(
                          child: Padding(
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
                          ),
                        );
                      }
                      return _PickerSearchBody(
                        controller: _searchController,
                        searchText: _searchText,
                        filteredPieces: _filterPieces(pieces),
                        onSearchChanged: (value) =>
                            setState(() => _searchText = value),
                        onClearSearch: _clearSearch,
                        onSelectPiece: _selectPiece,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerErrorCard extends StatelessWidget {
  const _PickerErrorCard({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Container(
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
            style: textTheme.bodyMedium?.copyWith(color: tokens.error),
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _PickerSearchBody extends StatelessWidget {
  const _PickerSearchBody({
    required this.controller,
    required this.searchText,
    required this.filteredPieces,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onSelectPiece,
  });

  final TextEditingController controller;
  final String searchText;
  final List<Piece> filteredPieces;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;
  final ValueChanged<Piece> onSelectPiece;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TextField(
          key: const ValueKey<String>('learn-picker-search-field'),
          controller: controller,
          textInputAction: TextInputAction.search,
          inputFormatters: <TextInputFormatter>[
            LengthLimitingTextInputFormatter(
              LearnPiecePickerSheet.maxSearchLength,
            ),
          ],
          onChanged: onSearchChanged,
          decoration: InputDecoration(
            hintText: 'Search title, composer, key, or file',
            prefixIcon: Icon(
              Icons.search_rounded,
              color: tokens.textMuted,
              size: 20,
            ),
            isDense: true,
            suffixIcon: searchText.isEmpty
                ? null
                : IconButton(
                    key: const ValueKey<String>('learn-picker-search-clear'),
                    tooltip: 'Clear search',
                    onPressed: onClearSearch,
                    icon: Icon(
                      Icons.close_rounded,
                      color: tokens.textMuted,
                      size: 20,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (filteredPieces.isEmpty)
          Flexible(
            child: SingleChildScrollView(
              key: const ValueKey<String>('learn-picker-no-matches'),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    'No pieces match "${searchText.trim()}".',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyMedium?.copyWith(
                      color: tokens.textMuted,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton(
                    onPressed: onClearSearch,
                    child: const Text('Clear search'),
                  ),
                ],
              ),
            ),
          )
        else
          Flexible(
            child: ListView.separated(
              key: const ValueKey<String>('learn-picker-list'),
              shrinkWrap: true,
              itemCount: filteredPieces.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (context, index) {
                final piece = filteredPieces[index];
                return _PickerPieceTile(
                  piece: piece,
                  onTap: () => onSelectPiece(piece),
                );
              },
            ),
          ),
      ],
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
