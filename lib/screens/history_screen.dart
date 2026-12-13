import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';

enum _HistorySort { highestRated, recentlyWatched }

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.entries,
    required this.onOpenDetails,
    required this.onDeleteHistory,
    required this.onOpenLogger,
  });

  final Stream<List<WatchlistEntry>> entries;
  final ValueChanged<WatchlistEntry> onOpenDetails;
  final Future<void> Function(WatchlistEntry) onDeleteHistory;
  final Future<void> Function() onOpenLogger;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  _HistorySort _sort = _HistorySort.highestRated;
  String _filter = 'All';
  bool _isOpeningLogger = false;

  Future<void> _openLogger() async {
    setState(() => _isOpeningLogger = true);
    try {
      final opening = widget.onOpenLogger();
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) setState(() => _isOpeningLogger = false);
      await opening;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('Could not open logger: $error')),
          );
      }
    } finally {
      if (mounted) setState(() => _isOpeningLogger = false);
    }
  }

  Future<void> _confirmRemove(WatchlistEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text(
          'Remove from History?',
          style: TextStyle(color: AppColors.textPrimary),
        ),
        content: Text(
          'Remove "${entry.title}" from your watch history?',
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
    if (confirmed == true) await widget.onDeleteHistory(entry);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<WatchlistEntry>>(
      stream: widget.entries,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Could not load watch history: ${snapshot.error}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.accent),
          );
        }

        final allHistory = snapshot.data!;
        final filtered = allHistory.where((entry) {
          if (_filter == 'Movies') {
            return entry.mediaType.toLowerCase() == 'movie';
          }
          if (_filter == 'Series') {
            return entry.mediaType.toLowerCase() != 'movie';
          }
          return true;
        }).toList();
        _sortHistory(filtered);
        final sections = _groupHistory(filtered).entries.toList()
          ..sort(
            (a, b) => _latestDate(b.value).compareTo(_latestDate(a.value)),
          );
        final historyContent = <Widget>[];
        for (final section in sections) {
          historyContent
            ..add(_TimelineHeading(label: section.key))
            ..add(const SizedBox(height: 9));
          for (final entry in section.value) {
            historyContent
              ..add(
                _HistoryCard(
                  entry: entry,
                  onTap: () => widget.onOpenDetails(entry),
                  onViewDetails: () => widget.onOpenDetails(entry),
                  onRemove: () => _confirmRemove(entry),
                ),
              )
              ..add(const SizedBox(height: 10));
          }
        }

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Watch History',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        PopupMenuButton<String>(
                          initialValue: _filter,
                          onSelected: (filter) =>
                              setState(() => _filter = filter),
                          color: AppColors.surface,
                          itemBuilder: (context) => [
                            for (final filter in const [
                              'All',
                              'Movies',
                              'Series',
                            ])
                              PopupMenuItem(value: filter, child: Text(filter)),
                          ],
                          child: _HistoryFilter(
                            label: _filter,
                            count: filtered.length,
                          ),
                        ),
                        const Spacer(),
                        PopupMenuButton<_HistorySort>(
                          initialValue: _sort,
                          onSelected: (sort) => setState(() => _sort = sort),
                          color: AppColors.surface,
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: _HistorySort.highestRated,
                              child: Text('User Rating (Highest)'),
                            ),
                            PopupMenuItem(
                              value: _HistorySort.recentlyWatched,
                              child: Text('Recently Watched'),
                            ),
                          ],
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.sort,
                                color: AppColors.accent,
                                size: 15,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _sort == _HistorySort.highestRated
                                    ? 'User Rating (Highest)'
                                    : 'Recently Watched',
                                style: const TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const Icon(
                                Icons.arrow_drop_down,
                                color: AppColors.textMuted,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (filtered.isEmpty)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: Text(
                      allHistory.isEmpty
                          ? 'Your watched titles will appear here.'
                          : 'No ${_filter.toLowerCase()} in your history yet.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                sliver: SliverList(
                  delegate: SliverChildListDelegate(historyContent),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              sliver: SliverToBoxAdapter(
                child: _LoggerCallout(
                  isOpening: _isOpeningLogger,
                  onPressed: _isOpeningLogger ? null : _openLogger,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _sortHistory(List<WatchlistEntry> history) {
    history.sort((a, b) {
      if (_sort == _HistorySort.highestRated) {
        final byRating = (b.rating ?? 0).compareTo(a.rating ?? 0);
        if (byRating != 0) return byRating;
      }
      return (b.watchedDate ?? DateTime.fromMillisecondsSinceEpoch(0))
          .compareTo(a.watchedDate ?? DateTime.fromMillisecondsSinceEpoch(0));
    });
  }

  Map<String, List<WatchlistEntry>> _groupHistory(
    List<WatchlistEntry> history,
  ) {
    final groups = <String, List<WatchlistEntry>>{};
    for (final entry in history) {
      final label = _timelineLabel(entry.watchedDate);
      groups.putIfAbsent(label, () => []).add(entry);
    }
    return groups;
  }

  DateTime _latestDate(List<WatchlistEntry> entries) {
    var latest = DateTime.fromMillisecondsSinceEpoch(0);
    for (final entry in entries) {
      final date = entry.watchedDate;
      if (date != null && date.isAfter(latest)) latest = date;
    }
    return latest;
  }
}

class _HistoryFilter extends StatelessWidget {
  const _HistoryFilter({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.filter_list, color: AppColors.accent, size: 14),
          const SizedBox(width: 5),
          Text(
            '$label ($count)',
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 3),
          const Icon(
            Icons.arrow_drop_down,
            color: AppColors.textMuted,
            size: 17,
          ),
        ],
      ),
    );
  }
}

class _TimelineHeading extends StatelessWidget {
  const _TimelineHeading({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: const BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.entry,
    required this.onTap,
    required this.onViewDetails,
    required this.onRemove,
  });

  final WatchlistEntry entry;
  final VoidCallback onTap;
  final VoidCallback onViewDetails;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(13),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 62,
                  height: 86,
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
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'History entry actions',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(minWidth: 48),
                          icon: const Icon(
                            Icons.more_vert,
                            color: AppColors.textMuted,
                            size: 18,
                          ),
                          color: AppColors.surfaceLow,
                          onSelected: (action) {
                            if (action == 'details') onViewDetails();
                            if (action == 'remove') onRemove();
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'details',
                              child: Text('View details'),
                            ),
                            PopupMenuItem(
                              value: 'remove',
                              child: Text('Remove from history'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Text(
                      '${entry.releaseDate?.year ?? '—'} · ${entry.mediaType}'
                      '${entry.runtimeMinutes == null ? '' : ' · ${entry.runtimeMinutes}m'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 5,
                      runSpacing: 4,
                      children: [
                        _MetadataBadge(
                          icon: Icons.star_rounded,
                          label: entry.rating == null
                              ? 'Not rated'
                              : '${entry.rating!.toStringAsFixed(1)} / 10',
                          accent: true,
                        ),
                        _MetadataBadge(
                          icon: Icons.calendar_today_outlined,
                          label: _formatWatchedDate(entry.watchedDate),
                        ),
                        if (entry.screeningFormat?.isNotEmpty == true)
                          _MetadataBadge(
                            icon: Icons.local_movies_outlined,
                            label: entry.screeningFormat!,
                          ),
                      ],
                    ),
                    if (entry.venue?.isNotEmpty == true) ...[
                      const SizedBox(height: 5),
                      Text(
                        entry.venue!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.accent,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (entry.reviewNotes?.isNotEmpty == true) ...[
                      const SizedBox(height: 5),
                      Text(
                        entry.reviewNotes!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetadataBadge extends StatelessWidget {
  const _MetadataBadge({
    required this.icon,
    required this.label,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: accent
            ? AppColors.accent.withValues(alpha: 0.12)
            : AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 10,
            color: accent ? AppColors.accent : AppColors.textMuted,
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: TextStyle(
              color: accent ? AppColors.accent : AppColors.textMuted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoggerCallout extends StatelessWidget {
  const _LoggerCallout({required this.isOpening, required this.onPressed});

  final bool isOpening;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.rate_review_outlined,
                  color: AppColors.background,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Just finished watching?',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Log your score, screening venue, and reactions.',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: onPressed,
              icon: isOpening
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        color: AppColors.background,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.refresh, size: 17),
              label: Text(isOpening ? 'Opening Logger...' : 'Open Logger'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.accent,
                foregroundColor: AppColors.background,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _timelineLabel(DateTime? watchedDate) {
  if (watchedDate == null) return 'Date not set';
  final date = watchedDate.toLocal();
  final today = DateTime.now();
  final startOfThisWeek = DateTime(
    today.year,
    today.month,
    today.day,
  ).subtract(Duration(days: today.weekday - DateTime.monday));
  final startOfLastWeek = startOfThisWeek.subtract(const Duration(days: 7));
  final localDate = DateTime(date.year, date.month, date.day);
  if (!localDate.isBefore(startOfThisWeek)) return 'This Week';
  if (!localDate.isBefore(startOfLastWeek)) return 'Last Week';
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${months[date.month - 1]} ${date.year}';
}

String _formatWatchedDate(DateTime? watchedDate) {
  if (watchedDate == null) return 'Date not set';
  final date = watchedDate.toLocal();
  return '${date.month}/${date.day}/${date.year}';
}
