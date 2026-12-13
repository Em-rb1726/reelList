import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../services/tmdb_service.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';

class ExploreScreen extends StatefulWidget {
  const ExploreScreen({
    super.key,
    required this.onOpenDetails,
    this.onSignOut,
    this.tmdbService,
    this.firestoreService,
  });

  final ValueChanged<WatchlistEntry> onOpenDetails;
  final VoidCallback? onSignOut;
  final TmdbService? tmdbService;
  final WatchlistStore? firestoreService;

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  static const _pageSize = 9;
  static const _tmdbPageSize = 20;

  late final TmdbService _tmdbService;
  late final WatchlistStore _watchlistStore;
  late final bool _ownsTmdbService;
  StreamSubscription<List<WatchlistEntry>>? _watchlistSubscription;

  _ExploreFilter _filter = _ExploreFilter.all;
  List<_ExploreTitle> _titles = const [];
  List<WatchlistEntry> _savedEntries = const [];
  final Set<String> _savingIds = {};
  Object? _watchlistError;
  Object? _loadError;
  int? _totalCount;
  int _page = 1;
  int _pageCount = 1;
  int _requestVersion = 0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tmdbService = widget.tmdbService ?? TmdbService();
    _watchlistStore = widget.firestoreService ?? FirestoreService();
    _ownsTmdbService = widget.tmdbService == null;
    _watchlistSubscription = _watchlistStore.watchlistEntries().listen(
      (entries) {
        if (!mounted) return;
        setState(() {
          _savedEntries = entries;
          _watchlistError = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _watchlistError = error);
      },
    );
    _loadPage();
  }

  @override
  void dispose() {
    _requestVersion++;
    _watchlistSubscription?.cancel();
    if (_ownsTmdbService) _tmdbService.close();
    super.dispose();
  }

  Future<void> _loadPage() async {
    final requestVersion = ++_requestVersion;
    final requestedPage = _page;
    final requestedFilter = _filter;
    setState(() {
      _isLoading = true;
      _loadError = null;
      _totalCount = null;
    });

    try {
      final sources = switch (requestedFilter) {
        _ExploreFilter.all => const [_ExploreMedia.movie, _ExploreMedia.series],
        _ExploreFilter.movies => const [_ExploreMedia.movie],
        _ExploreFilter.series => const [_ExploreMedia.series],
      };
      final responses = <_ExploreMedia, Map<int, Map<String, dynamic>>>{};
      final initialResponses = await Future.wait(
        sources.map((media) => _discover(media, 1)),
      );
      for (var index = 0; index < sources.length; index++) {
        responses[sources[index]] = {1: initialResponses[index]};
      }

      final movieCount = sources.contains(_ExploreMedia.movie)
          ? _resultCount(initialResponses[sources.indexOf(_ExploreMedia.movie)])
          : 0;
      final seriesCount = sources.contains(_ExploreMedia.series)
          ? _resultCount(
              initialResponses[sources.indexOf(_ExploreMedia.series)],
            )
          : 0;
      final totalCount = movieCount + seriesCount;
      final pageCount = math.max(1, (totalCount + _pageSize - 1) ~/ _pageSize);
      final page = requestedPage.clamp(1, pageCount);
      final start = (page - 1) * _pageSize;
      final end = math.min(start + _pageSize, totalCount);
      final slots = [
        for (var index = start; index < end; index++)
          _sourceAndIndex(index, requestedFilter, movieCount, seriesCount),
      ];
      final requiredPages = <_ExploreMedia, Set<int>>{};
      for (final slot in slots) {
        requiredPages
            .putIfAbsent(slot.media, () => <int>{})
            .add(slot.index ~/ _tmdbPageSize + 1);
      }

      final requests = <Future<void>>[];
      for (final entry in requiredPages.entries) {
        for (final pageNumber in entry.value) {
          if (pageNumber == 1) continue;
          requests.add(() async {
            final response = await _discover(entry.key, pageNumber);
            responses[entry.key]![pageNumber] = response;
          }());
        }
      }
      await Future.wait(requests);

      final decodedPages = <_ExploreMedia, Map<int, List<_ExploreTitle?>>>{};
      for (final media in sources) {
        decodedPages[media] = {
          for (final entry in responses[media]!.entries)
            entry.key: _decodeResults(entry.value, media),
        };
      }

      final titles = <_ExploreTitle>[];
      for (final slot in slots) {
        final sourcePage = slot.index ~/ _tmdbPageSize + 1;
        final sourceOffset = slot.index % _tmdbPageSize;
        final sourceResults = decodedPages[slot.media]?[sourcePage];
        if (sourceResults == null || sourceOffset >= sourceResults.length) {
          continue;
        }
        final title = sourceResults[sourceOffset];
        if (title != null) titles.add(title);
      }

      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _titles = titles;
        _totalCount = totalCount;
        _page = page;
        _pageCount = pageCount;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _loadError = error;
        _isLoading = false;
      });
    }
  }

  Future<Map<String, dynamic>> _discover(_ExploreMedia media, int page) {
    return switch (media) {
      _ExploreMedia.movie => _tmdbService.discoverMovies(page: page),
      _ExploreMedia.series => _tmdbService.discoverTv(page: page),
    };
  }

  int _resultCount(Map<String, dynamic> response) {
    final count = response['total_results'];
    if (count is num) return count.toInt();
    final results = response['results'];
    return results is List ? results.length : 0;
  }

  List<_ExploreTitle?> _decodeResults(
    Map<String, dynamic> response,
    _ExploreMedia media,
  ) {
    final results = response['results'];
    if (results is! List) {
      throw const FormatException('TMDB discovery response has no results.');
    }
    return results.map((item) {
      if (item is! Map) return null;
      final data = Map<String, dynamic>.from(item);
      final id = data['id'];
      final title = data['title'] ?? data['name'];
      if (id is! num || title is! String || title.trim().isEmpty) return null;

      final mediaType = media == _ExploreMedia.movie ? 'Movie' : 'Series';
      final releaseValue = data['release_date'] ?? data['first_air_date'];
      final releaseDate = releaseValue is String
          ? DateTime.tryParse(releaseValue)
          : null;
      final tmdbId = id.toString();
      final genreIds = data['genre_ids'];
      final firstGenreId = genreIds is List && genreIds.isNotEmpty
          ? genreIds.first
          : null;
      final voteCount = (data['vote_count'] as num?)?.toInt();
      final popularity = (data['popularity'] as num?)?.toDouble();
      final entry = WatchlistEntry(
        entryId: 'tmdb-${mediaType.toLowerCase()}-$tmdbId',
        catalogId: null,
        tmdbId: tmdbId,
        title: title,
        mediaType: mediaType,
        status: 'Want to Watch',
        posterUrl: _imageUrl(data['poster_path'], 'w500'),
        backdropUrl: _imageUrl(data['backdrop_path'], 'w780'),
        synopsis: data['overview'] is String
            ? data['overview'] as String
            : null,
        releaseDate: releaseDate,
        isManual: false,
        tmdbRating: (data['vote_average'] as num?)?.toDouble(),
      );
      return _ExploreTitle(
        entry: entry,
        voteCount: voteCount,
        popularity: popularity,
        primaryGenre: _genreName(firstGenreId, media),
      );
    }).toList();
  }

  ({_ExploreMedia media, int index}) _sourceAndIndex(
    int index,
    _ExploreFilter filter,
    int movieCount,
    int seriesCount,
  ) {
    if (filter == _ExploreFilter.movies) {
      return (media: _ExploreMedia.movie, index: index);
    }
    if (filter == _ExploreFilter.series) {
      return (media: _ExploreMedia.series, index: index);
    }

    if (movieCount >= seriesCount) {
      final alternatingCount = seriesCount * 2;
      if (index < alternatingCount) {
        return index.isEven
            ? (media: _ExploreMedia.movie, index: index ~/ 2)
            : (media: _ExploreMedia.series, index: index ~/ 2);
      }
      return (
        media: _ExploreMedia.movie,
        index: seriesCount + index - alternatingCount,
      );
    }

    final alternatingCount = movieCount * 2;
    if (index < alternatingCount) {
      return index.isEven
          ? (media: _ExploreMedia.movie, index: index ~/ 2)
          : (media: _ExploreMedia.series, index: index ~/ 2);
    }
    return (
      media: _ExploreMedia.series,
      index: movieCount + index - alternatingCount,
    );
  }

  String? _imageUrl(Object? path, String size) {
    if (path is! String || path.isEmpty) return null;
    return 'https://image.tmdb.org/t/p/$size$path';
  }

  String? _genreName(Object? id, _ExploreMedia media) {
    if (id is! num) return null;
    final common = <int, String>{
      12: 'Adventure',
      14: 'Fantasy',
      16: 'Animation',
      18: 'Drama',
      27: 'Horror',
      28: 'Action',
      35: 'Comedy',
      36: 'History',
      37: 'Western',
      53: 'Thriller',
      80: 'Crime',
      99: 'Documentary',
      878: 'Sci-Fi',
      9648: 'Mystery',
      10402: 'Music',
      10749: 'Romance',
      10751: 'Family',
      10752: 'War',
    };
    if (media == _ExploreMedia.series) {
      return switch (id.toInt()) {
        10759 => 'Action & Adventure',
        10762 => 'Kids',
        10763 => 'News',
        10764 => 'Reality',
        10765 => 'Sci-Fi & Fantasy',
        10766 => 'Soap',
        10767 => 'Talk',
        10768 => 'War & Politics',
        _ => common[id.toInt()],
      };
    }
    return common[id.toInt()];
  }

  bool _isSaved(WatchlistEntry title) {
    return _savedEntries.any(
      (entry) =>
          entry.tmdbId == title.tmdbId && entry.mediaType == title.mediaType,
    );
  }

  Future<void> _saveTitle(WatchlistEntry title) async {
    if (_isSaved(title) || _savingIds.contains(title.entryId)) return;
    setState(() => _savingIds.add(title.entryId));
    try {
      final matches = await _watchlistStore.findEntriesByTmdbIds([
        if (title.tmdbId != null) title.tmdbId!,
      ]);
      final duplicate = matches.any(
        (entry) =>
            entry.tmdbId == title.tmdbId && entry.mediaType == title.mediaType,
      );
      if (!duplicate) await _watchlistStore.saveEntry(title);
      if (!mounted) return;
      _showMessage(
        duplicate ? 'Already in your watchlist.' : 'Added to your watchlist.',
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not save ${title.title}: $error');
    } finally {
      if (mounted) setState(() => _savingIds.remove(title.entryId));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _selectFilter(_ExploreFilter filter) {
    if (_filter == filter) return;
    setState(() {
      _filter = filter;
      _page = 1;
    });
    _loadPage();
  }

  void _selectPage(int page) {
    if (page < 1 || page > _pageCount || page == _page) return;
    setState(() => _page = page);
    _loadPage();
  }

  @override
  Widget build(BuildContext context) {
    final totalCount = _totalCount;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(child: _buildHeader(context)),
            SliverToBoxAdapter(child: _buildFilters()),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                child: Row(
                  children: [
                    _CountChip(
                      label:
                          '${_filter.label} (${totalCount?.toString() ?? '...'})',
                    ),
                    const Spacer(),
                    if (_watchlistError != null)
                      const Tooltip(
                        message: 'Could not refresh saved-title state.',
                        child: Icon(
                          Icons.cloud_off_outlined,
                          color: AppColors.textMuted,
                          size: 15,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (_isLoading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: CircularProgressIndicator(color: AppColors.accent),
                ),
              )
            else if (_loadError != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _ExploreMessage(
                  icon: Icons.cloud_off_outlined,
                  title: 'Could not load TMDB titles.',
                  message: '$_loadError',
                  action: TextButton(
                    onPressed: _loadPage,
                    child: const Text('Try again'),
                  ),
                ),
              )
            else if (_titles.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: _ExploreMessage(
                  icon: Icons.movie_filter_outlined,
                  title: 'No titles found.',
                  message: 'There are no titles in this section right now.',
                ),
              )
            else ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
                sliver: SliverGrid(
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final title = _titles[index];
                    return _ExplorePosterCard(
                      title: title,
                      isSaved: _isSaved(title.entry),
                      isSaving: _savingIds.contains(title.entry.entryId),
                      onOpenDetails: () => widget.onOpenDetails(title.entry),
                      onSave: () => _saveTitle(title.entry),
                    );
                  }, childCount: _titles.length),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 13,
                    childAspectRatio: 0.49,
                  ),
                ),
              ),
              SliverToBoxAdapter(child: _buildPagination(totalCount ?? 0)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          ),
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: AppColors.accent.withValues(alpha: 0.35),
              ),
            ),
            child: const Icon(
              Icons.movie_creation_outlined,
              color: AppColors.accent,
              size: 19,
            ),
          ),
          const SizedBox(width: 9),
          const Text(
            '• Explore',
            style: TextStyle(
              color: AppColors.accent,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
          const Spacer(),
          if (widget.onSignOut != null)
            IconButton(
              tooltip: 'Sign out',
              onPressed: widget.onSignOut,
              icon: const Icon(Icons.logout, color: AppColors.textMuted),
            ),
        ],
      ),
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        height: 42,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surfaceLow,
          borderRadius: BorderRadius.circular(13),
        ),
        child: Row(
          children: [
            for (final filter in _ExploreFilter.values)
              Expanded(
                child: _FilterButton(
                  label: filter.label,
                  selected: _filter == filter,
                  onTap: () => _selectFilter(filter),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPagination(int totalCount) {
    final shown = _titles.length;
    final start = shown == 0 ? 0 : (_page - 1) * _pageSize + 1;
    final end = (_page - 1) * _pageSize + shown;
    final visiblePages = _pageCount <= 3
        ? List.generate(_pageCount, (index) => index + 1)
        : <int>[1, 2, 3];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Showing $start–$end of $totalCount titles',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                'Page $_page of $_pageCount',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: totalCount == 0 ? 0 : end / totalCount,
              minHeight: 3,
              backgroundColor: AppColors.surface,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _PageButton(
                label: '‹ Prev',
                enabled: _page > 1,
                onTap: () => _selectPage(_page - 1),
              ),
              const SizedBox(width: 4),
              for (final page in visiblePages) ...[
                _PageButton(
                  label: '$page',
                  selected: _page == page,
                  enabled: true,
                  onTap: () => _selectPage(page),
                ),
                const SizedBox(width: 4),
              ],
              if (_pageCount > 3) ...[
                const Text('…', style: TextStyle(color: AppColors.textMuted)),
                const SizedBox(width: 4),
              ],
              _PageButton(
                label: 'Next ›',
                enabled: _page < _pageCount,
                onTap: () => _selectPage(_page + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _ExploreMedia { movie, series }

enum _ExploreFilter {
  all('All'),
  movies('Movies'),
  series('Series');

  const _ExploreFilter(this.label);
  final String label;
}

class _ExploreTitle {
  const _ExploreTitle({
    required this.entry,
    required this.voteCount,
    required this.popularity,
    required this.primaryGenre,
  });

  final WatchlistEntry entry;
  final int? voteCount;
  final double? popularity;
  final String? primaryGenre;

  String get audienceLabel {
    if (voteCount != null && voteCount! > 0) {
      return '${_compactNumber(voteCount!)} votes';
    }
    if (popularity != null) return '${_compactNumber(popularity!)} pop';
    return 'TMDB';
  }
}

class _ExplorePosterCard extends StatelessWidget {
  const _ExplorePosterCard({
    required this.title,
    required this.isSaved,
    required this.isSaving,
    required this.onOpenDetails,
    required this.onSave,
  });

  final _ExploreTitle title;
  final bool isSaved;
  final bool isSaving;
  final VoidCallback onOpenDetails;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final entry = title.entry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: Material(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  child: InkWell(
                    onTap: onOpenDetails,
                    borderRadius: BorderRadius.circular(10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: PosterImage(
                        url: entry.posterUrl ?? '',
                        title: entry.title,
                        base64Data: entry.posterBase64,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 5,
                left: 5,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _PosterBadge(
                      label: '★ ${(entry.tmdbRating ?? 0).toStringAsFixed(1)}',
                      color: const Color(0xFF00A77A),
                    ),
                    const SizedBox(height: 3),
                    _PosterBadge(
                      label: title.audienceLabel,
                      color: const Color(0xDD121318),
                    ),
                  ],
                ),
              ),
              Positioned(
                top: 3,
                right: 3,
                child: SizedBox(
                  width: 28,
                  height: 28,
                  child: IconButton(
                    tooltip: isSaved ? 'Already saved' : 'Add to watchlist',
                    padding: EdgeInsets.zero,
                    onPressed: isSaved || isSaving ? null : onSave,
                    icon: isSaving
                        ? const SizedBox(
                            width: 13,
                            height: 13,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.accent,
                            ),
                          )
                        : Icon(
                            isSaved ? Icons.bookmark : Icons.bookmark_border,
                            size: 16,
                            color: isSaved
                                ? AppColors.accent
                                : AppColors.textPrimary,
                          ),
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xCC121318),
                      disabledBackgroundColor: const Color(0xCC121318),
                      shape: const CircleBorder(),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 5,
                left: 5,
                right: 5,
                child: Row(
                  children: [
                    _PosterBadge(
                      label: entry.releaseDate?.year.toString() ?? '—',
                      color: const Color(0xE6121318),
                    ),
                    const Spacer(),
                    _PosterBadge(
                      label: entry.mediaType == 'Movie' ? 'MOVIE' : 'TV',
                      color: entry.mediaType == 'Movie'
                          ? AppColors.accent
                          : const Color(0xFF303443),
                      foreground: entry.mediaType == 'Movie'
                          ? AppColors.background
                          : AppColors.textPrimary,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(
                entry.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 3),
            InkWell(
              onTap: onOpenDetails,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Info ›',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${title.primaryGenre ?? 'Catalog'} · #T${entry.tmdbId}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 8,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _PosterBadge extends StatelessWidget {
  const _PosterBadge({
    required this.label,
    required this.color,
    this.foreground = AppColors.textPrimary,
  });

  final String label;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: foreground,
          fontSize: 7,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.textMuted,
          fontSize: 9,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : Colors.transparent,
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppColors.background : AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _PageButton extends StatelessWidget {
  const _PageButton({
    required this.label,
    required this.enabled,
    required this.onTap,
    this.selected = false,
  });

  final String label;
  final bool enabled;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: enabled ? onTap : null,
      style: TextButton.styleFrom(
        foregroundColor: selected ? AppColors.background : AppColors.textMuted,
        disabledForegroundColor: AppColors.textMuted.withValues(alpha: 0.5),
        backgroundColor: selected ? AppColors.accent : AppColors.surface,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        minimumSize: const Size(30, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
      ),
      child: Text(
        label,
        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ExploreMessage extends StatelessWidget {
  const _ExploreMessage({
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: AppColors.textMuted, size: 28),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

String _compactNumber(num value) {
  if (value >= 1000000) return '${(value / 1000000).toStringAsFixed(1)}m';
  if (value >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
  return value % 1 == 0 ? value.toInt().toString() : value.toStringAsFixed(1);
}
