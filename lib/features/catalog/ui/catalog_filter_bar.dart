import 'package:material_ui/material_ui.dart';
import 'package:piano_exercises/features/catalog/domain/difficulty_tier.dart';
import 'package:piano_exercises/shared/music/music.dart';
import 'package:piano_exercises/shared/theme/theme.dart';

/// Compact Midnight Conservatory search bar and collapsible single-row filter strips.
class CatalogFilterBar extends StatefulWidget {
  const CatalogFilterBar({
    super.key,
    required this.searchText,
    required this.selectedTier,
    required this.selectedScale,
    required this.availableScales,
    required this.onSearchChanged,
    required this.onTierChanged,
    required this.onScaleChanged,
  });

  final String searchText;
  final DifficultyTier? selectedTier;
  final Scale? selectedScale;
  final List<Scale> availableScales;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<DifficultyTier?> onTierChanged;
  final ValueChanged<Scale?> onScaleChanged;

  @override
  State<CatalogFilterBar> createState() => _CatalogFilterBarState();
}

class _CatalogFilterBarState extends State<CatalogFilterBar> {
  late final TextEditingController _searchController;
  bool _filtersExpanded = true;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchText);
  }

  @override
  void didUpdateWidget(CatalogFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchText != oldWidget.searchText &&
        _searchController.text != widget.searchText) {
      _searchController.value = TextEditingValue(
        text: widget.searchText,
        selection: TextSelection.collapsed(offset: widget.searchText.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.semanticColors;
    final activeFilterCount =
        (widget.selectedTier != null ? 1 : 0) +
        (widget.selectedScale != null ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                key: const ValueKey<String>('catalog-search-field'),
                controller: _searchController,
                onChanged: widget.onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Search title, composer, key, or file',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: tokens.textMuted,
                    size: 20,
                  ),
                  isDense: true,
                  suffixIcon: widget.searchText.isEmpty
                      ? null
                      : IconButton(
                          key: const ValueKey<String>(
                            'catalog-search-clear-button',
                          ),
                          tooltip: 'Clear search',
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: tokens.textMuted,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            widget.onSearchChanged('');
                          },
                        ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            ActionChip(
              key: const ValueKey<String>('catalog-filter-toggle-button'),
              tooltip: _filtersExpanded ? 'Hide filters' : 'Show filters',
              avatar: Icon(
                Icons.tune_rounded,
                size: 16,
                color: activeFilterCount > 0
                    ? tokens.accentPrimary
                    : tokens.textMuted,
              ),
              label: Text(
                activeFilterCount > 0
                    ? 'Filters ($activeFilterCount)'
                    : 'Filters',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: activeFilterCount > 0
                      ? tokens.accentPrimary
                      : tokens.textPrimary,
                ),
              ),
              backgroundColor: activeFilterCount > 0
                  ? tokens.accentPrimary.withValues(alpha: 0.16)
                  : tokens.surface,
              side: BorderSide(
                color: activeFilterCount > 0
                    ? tokens.accentPrimary.withValues(alpha: 0.5)
                    : tokens.borderSubtle.withValues(alpha: 0.35),
              ),
              onPressed: () =>
                  setState(() => _filtersExpanded = !_filtersExpanded),
            ),
          ],
        ),
        if (_filtersExpanded) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.xs + 2,
            runSpacing: AppSpacing.xs + 2,
            children: <Widget>[
              _buildFilterChip(
                context,
                key: const ValueKey<String>('catalog-tier-chip-all'),
                label: 'All Tiers',
                selected: widget.selectedTier == null,
                onSelected: () => widget.onTierChanged(null),
                tokens: tokens,
              ),
              for (final tier in DifficultyTier.values)
                _buildFilterChip(
                  context,
                  key: ValueKey<String>('catalog-tier-chip-${tier.tier}'),
                  label: tier.label,
                  selected: widget.selectedTier == tier,
                  onSelected: () => widget.onTierChanged(
                    widget.selectedTier == tier ? null : tier,
                  ),
                  tokens: tokens,
                ),
            ],
          ),
          if (widget.availableScales.isNotEmpty) ...<Widget>[
            const SizedBox(height: AppSpacing.xs + 2),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  _buildFilterChip(
                    context,
                    key: const ValueKey<String>('catalog-scale-chip-all'),
                    label: 'All Keys',
                    selected: widget.selectedScale == null,
                    onSelected: () => widget.onScaleChanged(null),
                    tokens: tokens,
                  ),
                  for (final scale in widget.availableScales) ...<Widget>[
                    const SizedBox(width: AppSpacing.xs + 2),
                    _buildFilterChip(
                      context,
                      key: ValueKey<String>(
                        'catalog-scale-chip-${scale.label}',
                      ),
                      label: scale.label,
                      selected: widget.selectedScale == scale,
                      onSelected: () => widget.onScaleChanged(
                        widget.selectedScale == scale ? null : scale,
                      ),
                      tokens: tokens,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildFilterChip(
    BuildContext context, {
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    required AppSemanticColors tokens,
  }) {
    return ChoiceChip(
      key: key,
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      backgroundColor: tokens.surface,
      selectedColor: tokens.accentPrimary.withValues(alpha: 0.18),
      side: BorderSide(
        color: selected
            ? tokens.accentPrimary.withValues(alpha: 0.6)
            : tokens.borderSubtle.withValues(alpha: 0.32),
      ),
      label: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: selected ? tokens.accentPrimary : tokens.textPrimary,
        ),
      ),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}
