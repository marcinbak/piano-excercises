import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Single-CTA empty state for `LearnHubScreen` when zero learning plans exist.
class LearnEmptyState extends StatelessWidget {
  const LearnEmptyState({
    super.key,
    required this.hasLibraryPieces,
    required this.isBusy,
    required this.onAction,
  });

  final bool hasLibraryPieces;
  final bool isBusy;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      key: const ValueKey<String>('learn-empty-state'),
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
                Icons.school_outlined,
                size: 30,
                color: tokens.accentPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Guided Piece Learning',
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              hasLibraryPieces
                  ? 'Master any Library score step-by-step with stage ladders and adaptive 4-bar loops.'
                  : 'Import a .mxl or .musicxml score into Library to start guided piece learning.',
              style: textTheme.bodyMedium?.copyWith(color: tokens.textMuted),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton.icon(
              key: ValueKey<String>(
                hasLibraryPieces
                    ? 'learn-empty-choose-button'
                    : 'learn-empty-import-button',
              ),
              onPressed: isBusy ? null : onAction,
              icon: Icon(
                hasLibraryPieces
                    ? Icons.library_music_outlined
                    : Icons.file_upload_outlined,
              ),
              label: Text(
                hasLibraryPieces ? 'Choose Piece from Library' : 'Import Score',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Reserved-height loading skeleton avoiding layout shift during SQLite load.
class LearnLoadingSkeleton extends StatelessWidget {
  const LearnLoadingSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    return ListView(
      key: const ValueKey<String>('learn-loading-skeleton'),
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: <Widget>[
        const LinearProgressIndicator(),
        const SizedBox(height: AppSpacing.md),
        Container(
          height: 156,
          decoration: BoxDecoration(
            color: tokens.surface,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(
              color: tokens.borderSubtle.withValues(alpha: 0.25),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        for (var i = 0; i < 2; i += 1) ...<Widget>[
          Container(
            height: 88,
            decoration: BoxDecoration(
              color: tokens.surface,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(
                color: tokens.borderSubtle.withValues(alpha: 0.22),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm + 2),
        ],
      ],
    );
  }
}

/// Error-tinted fallback panel with one-tap retry for `LearnHubScreen`.
class LearnErrorState extends StatelessWidget {
  const LearnErrorState({
    super.key,
    required this.error,
    required this.onRetry,
  });

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      key: const ValueKey<String>('learn-error-state'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: tokens.error.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppRadii.control),
            border: Border.all(color: tokens.error),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.error_outline_rounded, color: tokens.error, size: 32),
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Could not load learning plans: $error',
                style: textTheme.bodyMedium?.copyWith(color: tokens.error),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.md),
              FilledButton.icon(
                key: const ValueKey<String>('learn-error-retry-button'),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
