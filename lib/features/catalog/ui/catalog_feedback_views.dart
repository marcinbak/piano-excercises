import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Dismissible error banner displayed at the top of the catalog screen.
class CatalogErrorBanner extends StatelessWidget {
  const CatalogErrorBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return Container(
      key: const ValueKey<String>('catalog-error-banner'),
      decoration: BoxDecoration(
        color: tokens.error.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadii.control),
        border: Border.all(color: tokens.error.withValues(alpha: 0.45)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, color: tokens.error, size: 20),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: tokens.error),
            ),
          ),
          IconButton(
            key: const ValueKey<String>('catalog-error-dismiss-button'),
            tooltip: 'Dismiss error',
            icon: Icon(Icons.close_rounded, color: tokens.error, size: 18),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// Empty catalog placeholder with a primary import CTA.
class CatalogEmptyState extends StatelessWidget {
  const CatalogEmptyState({super.key, required this.onImport});

  final VoidCallback? onImport;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      key: const ValueKey<String>('catalog-empty-state'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: tokens.accentPrimary.withValues(alpha: 0.14),
                shape: BoxShape.circle,
                border: Border.all(
                  color: tokens.accentPrimary.withValues(alpha: 0.4),
                ),
              ),
              child: Icon(
                Icons.library_music_rounded,
                size: 30,
                color: tokens.accentPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Your Repertoire Awaits',
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'No pieces in your catalog yet.\n'
              'Import a .mxl, .musicxml, or .zip score bundle.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              key: const ValueKey<String>('catalog-empty-import-button'),
              onPressed: onImport,
              icon: const Icon(Icons.file_upload_outlined),
              label: const Text('Import Score'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Filtered empty state with a button to reset active search and chips.
class CatalogNoMatchesState extends StatelessWidget {
  const CatalogNoMatchesState({super.key, required this.onClearFilters});

  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      key: const ValueKey<String>('catalog-no-matches-state'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.search_off_rounded, size: 36, color: tokens.textMuted),
            const SizedBox(height: AppSpacing.md),
            Text(
              'No pieces match your current search or filters.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              key: const ValueKey<String>('catalog-clear-filters-button'),
              onPressed: onClearFilters,
              child: const Text('Clear Filters'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Prompts the user to confirm deleting a piece or arrangement variant.
Future<bool?> showConfirmDeleteDialog(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final tokens = dialogContext.semanticColors;
      final isDark = Theme.of(dialogContext).brightness == Brightness.dark;
      return AlertDialog(
        key: const ValueKey<String>('confirm-delete-dialog'),
        title: Text(title),
        content: Text(message),
        actions: <Widget>[
          TextButton(
            key: const ValueKey<String>('cancel-delete-button'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const ValueKey<String>('confirm-delete-button'),
            style: FilledButton.styleFrom(
              backgroundColor: tokens.error,
              foregroundColor: isDark
                  ? const Color(0xFF1A0A0A)
                  : const Color(0xFFFFFFFF),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );
}
