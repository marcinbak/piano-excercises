import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/catalog.dart';
import 'package:piano_exercises/features/piece_practice/domain/score_simplification.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// User choice returned by [PieceSimplifySheet.show].
sealed class PieceSimplifySheetResult {
  const PieceSimplifySheetResult();
}

/// Applies live simplification options to the active practice session.
final class PieceSimplifyApply extends PieceSimplifySheetResult {
  const PieceSimplifyApply(this.options);

  final ScoreSimplificationOptions options;
}

/// Persists the simplified [Score] as a new attached [ScoreVariant] on the piece.
final class PieceSimplifySaveVariant extends PieceSimplifySheetResult {
  const PieceSimplifySaveVariant({
    required this.options,
    required this.difficultyTier,
    required this.label,
  });

  final ScoreSimplificationOptions options;
  final DifficultyTier difficultyTier;
  final String label;
}

/// Suggests a default lower [DifficultyTier] for a simplified arrangement.
DifficultyTier suggestSimplifiedTier(DifficultyTier sourceTier) {
  final target = (sourceTier.tier - 1).clamp(1, 5);
  return DifficultyTier.fromTier(target);
}

/// Modal bottom sheet configuring on-device key transposition and voice reduction.
class PieceSimplifySheet extends StatefulWidget {
  const PieceSimplifySheet({
    super.key,
    required this.sourceScore,
    required this.sourceVariant,
    required this.initialOptions,
    required this.canSaveVariant,
  });

  final Score sourceScore;
  final ScoreVariant sourceVariant;
  final ScoreSimplificationOptions initialOptions;
  final bool canSaveVariant;

  /// Opens the simplify sheet; returns `null` when dismissed without action.
  static Future<PieceSimplifySheetResult?> show(
    BuildContext context, {
    required Score sourceScore,
    required ScoreVariant sourceVariant,
    required ScoreSimplificationOptions initialOptions,
    required bool canSaveVariant,
  }) {
    return showModalBottomSheet<PieceSimplifySheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => PieceSimplifySheet(
        sourceScore: sourceScore,
        sourceVariant: sourceVariant,
        initialOptions: initialOptions,
        canSaveVariant: canSaveVariant,
      ),
    );
  }

  @override
  State<PieceSimplifySheet> createState() => _PieceSimplifySheetState();
}

class _PieceSimplifySheetState extends State<PieceSimplifySheet> {
  late ScoreSimplificationOptions _options;
  late DifficultyTier _saveTier;
  late TextEditingController _labelController;
  bool _labelEditedManually = false;

  bool get _isAlreadyNaturalKey =>
      widget.sourceScore.scale.keySignature.fifths == 0;

  @override
  void initState() {
    super.initState();
    _options = widget.initialOptions;
    _saveTier = suggestSimplifiedTier(widget.sourceVariant.difficultyTier);
    _labelController = TextEditingController(
      text: _options.suggestedVariantLabel(widget.sourceScore),
    );
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  void _updateOptions(ScoreSimplificationOptions next) {
    setState(() {
      _options = next;
      if (!_labelEditedManually) {
        _labelController.text = next.suggestedVariantLabel(widget.sourceScore);
      }
    });
  }

  String _keySummaryText() {
    final fifths = widget.sourceScore.scale.keySignature.fifths;
    if (fifths == 0) {
      return 'Already in ${widget.sourceScore.scale.label} (no key accidentals).';
    }
    final targetLabel = widget.sourceScore.scale.mode == ScaleMode.minor
        ? 'A Minor'
        : 'C Major';
    final count = fifths.abs();
    final kind = fifths > 0
        ? (count == 1 ? 'sharp' : 'sharps')
        : (count == 1 ? 'flat' : 'flats');
    return '${widget.sourceScore.scale.label} → $targetLabel ($count $kind removed)';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.semanticColors;
    final modifies = _options.modifiesScore(widget.sourceScore);

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppSpacing.md),
                decoration: BoxDecoration(
                  color: tokens.borderSubtle.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppRadii.pill),
                ),
              ),
            ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Simplify Score',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (!_options.isIdentity)
                  TextButton(
                    key: const ValueKey<String>('simplify-reset-button'),
                    onPressed: () =>
                        _updateOptions(ScoreSimplificationOptions.original),
                    child: const Text('Reset'),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Key Signature', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                ChoiceChip(
                  key: const ValueKey<String>('simplify-key-original'),
                  showCheckmark: false,
                  label: Text(widget.sourceScore.scale.label),
                  selected: _options.keyMode == KeySimplificationMode.original,
                  onSelected: (_) => _updateOptions(
                    _options.copyWith(keyMode: KeySimplificationMode.original),
                  ),
                ),
                ChoiceChip(
                  key: const ValueKey<String>('simplify-key-natural'),
                  showCheckmark: false,
                  label: Text(
                    widget.sourceScore.scale.mode == ScaleMode.minor
                        ? 'A Minor (No #/b)'
                        : 'C Major (No #/b)',
                  ),
                  selected:
                      _options.keyMode == KeySimplificationMode.naturalKey,
                  onSelected: _isAlreadyNaturalKey
                      ? null
                      : (_) => _updateOptions(
                          _options.copyWith(
                            keyMode: KeySimplificationMode.naturalKey,
                          ),
                        ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _keySummaryText(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: tokens.textMuted,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Chord Density', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: <Widget>[
                for (final mode in VoiceReductionMode.values)
                  ChoiceChip(
                    key: ValueKey<String>('simplify-voice-${mode.name}'),
                    showCheckmark: false,
                    label: Text(mode.label),
                    selected: _options.voiceMode == mode,
                    onSelected: (_) =>
                        _updateOptions(_options.copyWith(voiceMode: mode)),
                  ),
              ],
            ),
            if (widget.canSaveVariant && modifies) ...<Widget>[
              const SizedBox(height: AppSpacing.lg),
              Divider(color: tokens.borderSubtle.withValues(alpha: 0.35)),
              const SizedBox(height: AppSpacing.sm),
              Text('Save as Arrangement', style: theme.textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              TextField(
                key: const ValueKey<String>('simplify-variant-label-field'),
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'Arrangement label',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => _labelEditedManually = true,
              ),
              const SizedBox(height: AppSpacing.sm),
              DifficultyTierSelector(
                selectedTier: _saveTier,
                onChanged: (tier) => setState(() => _saveTier = tier),
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                key: const ValueKey<String>('simplify-save-variant-button'),
                icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                label: const Text('Save as Arrangement'),
                onPressed: () {
                  final label = _labelController.text.trim();
                  Navigator.of(context).pop(
                    PieceSimplifySaveVariant(
                      options: _options,
                      difficultyTier: _saveTier,
                      label: label.isEmpty
                          ? _options.suggestedVariantLabel(widget.sourceScore)
                          : label,
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              key: const ValueKey<String>('simplify-apply-button'),
              onPressed: () =>
                  Navigator.of(context).pop(PieceSimplifyApply(_options)),
              child: Text(
                modifies ? 'Apply for Practice' : 'Use Original Score',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
