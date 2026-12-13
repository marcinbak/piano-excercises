import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/domain/piece.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Displays a Midnight Conservatory [Piece] repertoire card with attached [ScoreVariant]s.
class PieceCatalogCard extends StatelessWidget {
  const PieceCatalogCard({
    super.key,
    required this.piece,
    required this.onAttachVariant,
    required this.onDeletePiece,
    required this.onDeleteVariant,
    this.onSelectVariant,
    this.onEditVariant,
  });

  final Piece piece;
  final VoidCallback onAttachVariant;
  final VoidCallback onDeletePiece;
  final ValueChanged<ScoreVariant> onDeleteVariant;
  final void Function(Piece piece, ScoreVariant variant)? onSelectVariant;
  final void Function(Piece piece, ScoreVariant variant)? onEditVariant;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;

    return Container(
      key: ValueKey<String>('piece-card-${piece.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.md),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: tokens.surface,
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.35)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onSelectVariant == null
              ? null
              : () => onSelectVariant!(piece, piece.variants.first),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  width: 3,
                  color: tokens.accentPrimary.withValues(alpha: 0.75),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md + 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    piece.title,
                                    style: theme.textTheme.titleMedium,
                                  ),
                                  if (piece.artist.isNotEmpty) ...<Widget>[
                                    const SizedBox(height: 2),
                                    Text(
                                      piece.artist,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(color: tokens.textMuted),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            IconButton(
                              key: ValueKey<String>(
                                'piece-attach-variant-button-${piece.id}',
                              ),
                              tooltip: 'Attach arrangement',
                              visualDensity: VisualDensity.compact,
                              color: tokens.textMuted,
                              icon: const Icon(
                                Icons.add_circle_outline_rounded,
                                size: 20,
                              ),
                              onPressed: onAttachVariant,
                            ),
                            IconButton(
                              key: ValueKey<String>(
                                'piece-delete-button-${piece.id}',
                              ),
                              tooltip: 'Delete piece',
                              visualDensity: VisualDensity.compact,
                              color: tokens.textMuted,
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                              ),
                              onPressed: onDeletePiece,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Wrap(
                          spacing: AppSpacing.xs + 2,
                          runSpacing: AppSpacing.xs + 2,
                          children: <Widget>[
                            _MetaTag(label: piece.scale.label, highlight: true),
                            _MetaTag(label: piece.difficultySummary),
                            _MetaTag(
                              label: piece.variants.length == 1
                                  ? '1 arrangement'
                                  : '${piece.variants.length} arrangements',
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm + 2),
                        for (final variant in piece.variants)
                          _VariantRow(
                            pieceId: piece.id,
                            variant: variant,
                            onOpen: onSelectVariant == null
                                ? null
                                : () => onSelectVariant!(piece, variant),
                            onEdit: onEditVariant == null
                                ? null
                                : () => onEditVariant!(piece, variant),
                            onDelete: () => onDeleteVariant(variant),
                          ),
                      ],
                    ),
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

class _MetaTag extends StatelessWidget {
  const _MetaTag({required this.label, this.highlight = false});

  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm + 2,
        vertical: 3,
      ),
      decoration: BoxDecoration(
        color: highlight
            ? tokens.accentPrimary.withValues(alpha: 0.14)
            : tokens.elevated,
        borderRadius: BorderRadius.circular(AppRadii.pill),
        border: Border.all(
          color: highlight
              ? tokens.accentPrimary.withValues(alpha: 0.4)
              : tokens.borderSubtle.withValues(alpha: 0.25),
        ),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: highlight ? tokens.accentPrimary : tokens.textMuted,
        ),
      ),
    );
  }
}

class _VariantRow extends StatelessWidget {
  const _VariantRow({
    required this.pieceId,
    required this.variant,
    required this.onOpen,
    required this.onDelete,
    this.onEdit,
  });

  final String pieceId;
  final ScoreVariant variant;
  final VoidCallback? onOpen;
  final VoidCallback onDelete;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;
    return Container(
      key: ValueKey<String>('piece-variant-badge-$pieceId-${variant.id}'),
      margin: const EdgeInsets.only(top: AppSpacing.xs + 2),
      decoration: BoxDecoration(
        color: tokens.elevated,
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: tokens.borderSubtle.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: InkWell(
              key: ValueKey<String>('open_variant_${variant.id}'),
              borderRadius: BorderRadius.circular(AppRadii.control),
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.sm + 2,
                  vertical: AppSpacing.sm,
                ),
                child: Row(
                  children: <Widget>[
                    if (onOpen != null) ...<Widget>[
                      Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          color: tokens.accentPrimary.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          size: 16,
                          color: tokens.accentPrimary,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Tier ${variant.difficultyTier.tier}: ${variant.label}',
                            style: theme.textTheme.labelLarge,
                          ),
                          Text(
                            variant.fileName,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: tokens.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (onEdit != null)
            IconButton(
              key: ValueKey<String>('variant-edit-button-${variant.id}'),
              tooltip: 'Edit arrangement',
              visualDensity: VisualDensity.compact,
              color: tokens.textMuted,
              icon: const Icon(Icons.edit_outlined, size: 18),
              onPressed: onEdit,
            ),
          IconButton(
            key: ValueKey<String>('variant-delete-button-${variant.id}'),
            tooltip: 'Remove arrangement',
            visualDensity: VisualDensity.compact,
            color: tokens.textMuted,
            icon: const Icon(Icons.close_rounded, size: 18),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
