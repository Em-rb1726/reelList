import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';
import 'edit_entry.dart';

class WatchlistScreen extends StatefulWidget {
  const WatchlistScreen({
    super.key,
    required this.entries,
    required this.watchlistStore,
    required this.onOpenDetails,
    required this.onAdd,
  });

  final List<WatchlistEntry> entries;
  final WatchlistStore watchlistStore;
  final ValueChanged<WatchlistEntry> onOpenDetails;
  final VoidCallback onAdd;

  @override
  State<WatchlistScreen> createState() => _WatchlistScreenState();
}

class _WatchlistScreenState extends State<WatchlistScreen> {
  static const _filters = ['All', 'Movies', 'Series', 'Custom Entries'];
  static const _sortOptions = ['Recently Added', 'Title A–Z', 'Release Year'];

  String _filter = 'All';
  String _sort = 'Recently Added';
  bool _showGrid = true;

  int _countFor(String filter) {
    return switch (filter) {
      'Movies' =>
        widget.entries
            .where((entry) => entry.mediaType.toLowerCase() == 'movie')
            .length,
      'Series' =>
        widget.entries
            .where(
              (entry) =>
                  entry.mediaType.toLowerCase() == 'series' ||
                  entry.mediaType.toLowerCase() == 'tv',
            )
            .length,
      'Custom Entries' =>
        widget.entries.where((entry) => entry.isManual).length,
      _ => widget.entries.length,
    };
  }

  bool _matchesFilter(WatchlistEntry entry) {
    return switch (_filter) {
      'Movies' => entry.mediaType.toLowerCase() == 'movie',
      'Series' =>
        entry.mediaType.toLowerCase() == 'series' ||
            entry.mediaType.toLowerCase() == 'tv',
      'Custom Entries' => entry.isManual,
      _ => true,
    };
  }

  List<WatchlistEntry> _sorted(List<WatchlistEntry> entries) {
    final indexed = entries.asMap().entries.toList();
    indexed.sort((left, right) {
      final a = left.value;
      final b = right.value;
      final comparison = switch (_sort) {
        'Title A–Z' => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        'Release Year' => (b.releaseDate?.year ?? 0).compareTo(
          a.releaseDate?.year ?? 0,
        ),
        _ => (b.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.createdAt?.millisecondsSinceEpoch ?? 0,
        ),
      };
      return comparison == 0 ? left.key.compareTo(right.key) : comparison;
    });
    return indexed.map((entry) => entry.value).toList();
  }

  List<WatchlistEntry> get _manualEntries => _sorted(
    widget.entries
        .where((entry) => entry.isManual && _matchesFilter(entry))
        .toList(),
  );

  List<WatchlistEntry> get _catalogEntries => _sorted(
    widget.entries
        .where((entry) => !entry.isManual && _matchesFilter(entry))
        .toList(),
  );

  Future<void> _editEntry(WatchlistEntry entry) async {
    final outcome = await showModalBottomSheet<EditEntryOutcome>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLow,
      builder: (context) =>
          EditEntrySheet(entry: entry, watchlistStore: widget.watchlistStore),
    );
    if (outcome == null || !mounted) return;
    _showMessage(
      outcome.wasDeleted
          ? 'Removed ${outcome.title} from your watchlist.'
          : 'Updated ${outcome.title}.',
    );
  }

  Future<void> _deleteEntry(WatchlistEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text(
          'Remove from Watchlist?',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: Text(
          'Remove "${entry.title}" from your watchlist?',
          style: const TextStyle(color: AppColors.textMuted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.accent),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await widget.watchlistStore.deleteEntry(entry.entryId);
      if (mounted) _showMessage('Removed ${entry.title} from your watchlist.');
    } catch (error) {
      if (mounted) _showMessage('Could not remove ${entry.title}: $error');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final manualEntries = _manualEntries;
    final catalogEntries = _catalogEntries;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                const Text(
                  'Watchlist',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 27,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: 11),
                _CountPill(count: widget.entries.length),
                const Spacer(),
                IconButton(
                  tooltip: _showGrid ? 'Show list view' : 'Show grid view',
                  onPressed: () => setState(() => _showGrid = !_showGrid),
                  icon: Icon(
                    _showGrid ? Icons.view_list_rounded : Icons.grid_view,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: SizedBox(
            height: 48,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
              scrollDirection: Axis.horizontal,
              children: [
                for (final filter in _filters)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('$filter  ${_countFor(filter)}'),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() => _filter = filter),
                      selectedColor: AppColors.accent,
                      backgroundColor: AppColors.surface,
                      side: BorderSide(
                        color: _filter == filter
                            ? AppColors.accent
                            : Colors.white.withValues(alpha: 0.08),
                      ),
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        color: _filter == filter
                            ? AppColors.background
                            : AppColors.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 5, 20, 18),
            child: Row(
              children: [
                const Text(
                  'Sorted by:',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 12),
                ),
                const SizedBox(width: 5),
                DropdownButton<String>(
                  value: _sort,
                  dropdownColor: AppColors.surface,
                  underline: const SizedBox.shrink(),
                  icon: const Icon(
                    Icons.keyboard_arrow_down,
                    color: AppColors.accent,
                    size: 18,
                  ),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  items: [
                    for (final option in _sortOptions)
                      DropdownMenuItem(value: option, child: Text(option)),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _sort = value);
                  },
                ),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 11),
          sliver: SliverToBoxAdapter(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MY CUSTOM ENTRIES',
                        style: TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Created via manual entry flow',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  key: const ValueKey('watchlist-new-entry'),
                  onPressed: widget.onAdd,
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('+ New'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (manualEntries.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
              child: Text(
                widget.entries.isEmpty
                    ? 'Your watchlist is empty.'
                    : 'No custom entries match this filter.',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ),
          )
        else
          SliverToBoxAdapter(
            child: SizedBox(
              height: 174,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                itemCount: manualEntries.length,
                separatorBuilder: (_, _) => const SizedBox(width: 11),
                itemBuilder: (context, index) => _CustomEntryCard(
                  entry: manualEntries[index],
                  onEdit: () => _editEntry(manualEntries[index]),
                  onDelete: () => _deleteEntry(manualEntries[index]),
                ),
              ),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 21, 20, 12),
          sliver: SliverToBoxAdapter(
            child: Text(
              'SAVED FROM EXPLORE / TMDB',
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
          ),
        ),
        if (catalogEntries.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
              child: Text(
                _filter == 'Custom Entries'
                    ? 'Custom entries are shown above.'
                    : 'No saved Explore titles yet.',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
              ),
            ),
          )
        else if (_showGrid)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _CatalogGridCard(
                  entry: catalogEntries[index],
                  onTap: () => widget.onOpenDetails(catalogEntries[index]),
                ),
                childCount: catalogEntries.length,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 11,
                mainAxisSpacing: 15,
                childAspectRatio: 0.55,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            sliver: SliverList.separated(
              itemCount: catalogEntries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 9),
              itemBuilder: (context, index) => _CatalogListCard(
                entry: catalogEntries[index],
                onTap: () => widget.onOpenDetails(catalogEntries[index]),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 7, 20, 28),
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 15, 13, 15),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.2),
                ),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Can't find a title? →",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Add film festivals, VHS bootlegs & web series',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    key: const ValueKey('watchlist-add-custom'),
                    tooltip: 'Add custom entry',
                    onPressed: widget.onAdd,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.background,
                    ),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          '$count Titles',
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CustomEntryCard extends StatelessWidget {
  const _CustomEntryCard({
    required this.entry,
    required this.onEdit,
    required this.onDelete,
  });

  final WatchlistEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final metadata = [
      if (entry.releaseDate != null) '${entry.releaseDate!.year}',
      if (entry.runtimeMinutes != null) '${entry.runtimeMinutes} min',
      entry.screeningFormat ?? entry.mediaType,
    ].join(' · ');
    return Container(
      width: 286,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(9),
            child: SizedBox(
              width: 76,
              height: 112,
              child: PosterImage(
                url: entry.posterUrl ?? '',
                title: entry.title,
                base64Data: entry.posterBase64,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PosterTag(label: 'CUSTOM ENTRY'),
                const SizedBox(height: 7),
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  metadata,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 10,
                  ),
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(child: _StatusPill(status: entry.status)),
                    IconButton(
                      tooltip: 'Edit ${entry.title}',
                      onPressed: onEdit,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.textMuted,
                        size: 17,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Delete ${entry.title}',
                      onPressed: onDelete,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.delete_outline,
                        color: AppColors.accent,
                        size: 17,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final label = switch (status.toLowerCase()) {
      'want-to-watch' || 'want to watch' => 'Want to Watch',
      'streaming' || 'watching' => 'Watching',
      'completed' => 'Completed',
      'owned' => 'Owned',
      _ => status,
    };
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _CatalogGridCard extends StatelessWidget {
  const _CatalogGridCard({required this.entry, required this.onTap});

  final WatchlistEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: PosterImage(
                    url: entry.posterUrl ?? '',
                    title: entry.title,
                    base64Data: entry.posterBase64,
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: PosterTag(
                    label: (entry.screeningFormat ?? entry.mediaType)
                        .toUpperCase(),
                  ),
                ),
                if (entry.tmdbRating != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '★ ${entry.tmdbRating!.toStringAsFixed(1)}',
                        style: const TextStyle(
                          color: AppColors.accent,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 7),
          Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${entry.releaseDate?.year ?? '—'} · ${entry.mediaType}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 9),
          ),
        ],
      ),
    );
  }
}

class _CatalogListCard extends StatelessWidget {
  const _CatalogListCard({required this.entry, required this.onTap});

  final WatchlistEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 49,
                  height: 70,
                  child: PosterImage(
                    url: entry.posterUrl ?? '',
                    title: entry.title,
                    base64Data: entry.posterBase64,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${entry.releaseDate?.year ?? '—'} · ${entry.mediaType}',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (entry.tmdbRating != null)
                Text(
                  '★ ${entry.tmdbRating!.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
