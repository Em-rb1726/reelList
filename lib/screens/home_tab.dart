import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../services/tmdb_service.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';
import 'explore_screen.dart';
import 'profile_screen.dart';

class HomeTab extends StatefulWidget {
  const HomeTab({
    super.key,
    required this.titles,
    required this.allTitles,
    required this.filter,
    required this.onFilterChanged,
    required this.onOpenDetails,
    required this.onAdd,
    this.onSignOut,
    this.tmdbService,
    this.firestoreService,
    this.profilePhotoBase64,
  });

  final List<WatchlistEntry> titles;
  final List<WatchlistEntry> allTitles;
  final String filter;
  final ValueChanged<String> onFilterChanged;
  final ValueChanged<WatchlistEntry> onOpenDetails;
  final VoidCallback onAdd;
  final VoidCallback? onSignOut;
  final TmdbService? tmdbService;
  final WatchlistStore? firestoreService;
  final String? profilePhotoBase64;

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  final _searchController = TextEditingController();
  final _savingEntryIds = <String>{};
  final _searchResults = <WatchlistEntry>[];
  late final TmdbService _tmdbService;
  late final WatchlistStore _firestoreService;
  late final bool _ownsTmdbService;
  Timer? _searchDebounce;
  late Future<List<WatchlistEntry>> _discoveryFuture;
  String _searchQuery = '';
  Object? _searchError;
  bool _isSearching = false;
  int _searchVersion = 0;
  bool _showContinueWatching = true;
  String? _profilePhotoBase64;

  @override
  void initState() {
    super.initState();
    _tmdbService = widget.tmdbService ?? TmdbService();
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _ownsTmdbService = widget.tmdbService == null;
    _discoveryFuture = _fetchDiscovery();
    _profilePhotoBase64 = widget.profilePhotoBase64;
  }

  @override
  void didUpdateWidget(covariant HomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.profilePhotoBase64 != widget.profilePhotoBase64) {
      _profilePhotoBase64 = widget.profilePhotoBase64;
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    if (_ownsTmdbService) _tmdbService.close();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final query = value.trim();
    final version = ++_searchVersion;
    setState(() {
      _searchQuery = query;
      _searchResults.clear();
      _searchError = null;
      _isSearching = query.isNotEmpty;
    });
    if (query.isEmpty) return;

    _searchDebounce = Timer(
      const Duration(milliseconds: 350),
      () => _searchTitles(query, version),
    );
  }

  Future<void> _searchTitles(String query, int version) async {
    try {
      final response = await _tmdbService.searchMulti(query);
      final results = TmdbService.entriesFromSearchResponse(response);
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _searchResults
          ..clear()
          ..addAll(results);
        _isSearching = false;
      });
    } catch (error) {
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _isSearching = false;
        _searchError = error;
      });
    }
  }

  Future<List<WatchlistEntry>> _fetchDiscovery() async {
    final responses = await Future.wait([
      _tmdbService.discoverMovies(),
      _tmdbService.discoverTv(),
    ]);
    final movies = _entriesFromResponse(responses[0], mediaType: 'Movie');
    final series = _entriesFromResponse(responses[1], mediaType: 'Series');
    final entries = <WatchlistEntry>[];

    for (
      var index = 0;
      index < movies.length || index < series.length;
      index++
    ) {
      if (index < movies.length) entries.add(movies[index]);
      if (index < series.length) entries.add(series[index]);
    }
    return entries;
  }

  List<WatchlistEntry> _entriesFromResponse(
    Map<String, dynamic> response, {
    required String mediaType,
  }) {
    final results = response['results'];
    if (results is! List) {
      throw const FormatException('TMDB discovery response has no results.');
    }

    final entries = <WatchlistEntry>[];
    for (final item in results) {
      if (item is! Map) continue;
      final data = Map<String, dynamic>.from(item);
      final id = data['id'];
      final title = data['title'] ?? data['name'];
      if (id is! num || title is! String || title.trim().isEmpty) continue;

      final releaseValue = data['release_date'] ?? data['first_air_date'];
      final releaseDate = releaseValue is String
          ? DateTime.tryParse(releaseValue)
          : null;
      entries.add(
        WatchlistEntry(
          entryId: 'tmdb-${mediaType.toLowerCase()}-$id',
          catalogId: null,
          tmdbId: id.toString(),
          title: title,
          mediaType: mediaType,
          status: 'Want to Watch',
          posterUrl: _tmdbImage(data['poster_path'], 'w500'),
          backdropUrl: _tmdbImage(data['backdrop_path'], 'w780'),
          synopsis: data['overview'] as String?,
          releaseDate: releaseDate,
          isManual: false,
          tmdbRating: (data['vote_average'] as num?)?.toDouble(),
        ),
      );
    }
    return entries;
  }

  String? _tmdbImage(Object? path, String size) {
    if (path is! String || path.isEmpty) return null;
    return 'https://image.tmdb.org/t/p/$size$path';
  }

  Future<void> _saveTitle(WatchlistEntry title) async {
    if (_savingEntryIds.contains(title.entryId) || _isAlreadySaved(title)) {
      return;
    }

    setState(() => _savingEntryIds.add(title.entryId));
    try {
      final currentEntries = await _firestoreService.findEntriesByTmdbIds([
        if (title.tmdbId != null) title.tmdbId!,
      ]);
      WatchlistEntry? existingEntry;
      for (final entry in currentEntries) {
        if (entry.tmdbId == title.tmdbId &&
            entry.mediaType == title.mediaType) {
          existingEntry = entry;
          break;
        }
      }
      if (existingEntry == null) {
        await _firestoreService.saveEntry(title);
      }
      if (!mounted) return;
      _showMessage(
        existingEntry != null
            ? 'Already in your watchlist.'
            : 'Added to your watchlist.',
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not save ${title.title}: $error');
    } finally {
      if (mounted) setState(() => _savingEntryIds.remove(title.entryId));
    }
  }

  bool _isAlreadySaved(WatchlistEntry title) {
    return widget.allTitles.any(
      (entry) =>
          entry.tmdbId != null &&
          entry.tmdbId == title.tmdbId &&
          entry.mediaType == title.mediaType,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openExplore() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ExploreScreen(
          tmdbService: _tmdbService,
          firestoreService: _firestoreService,
          onOpenDetails: widget.onOpenDetails,
          onSignOut: widget.onSignOut,
        ),
      ),
    );
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          initialPhotoBase64: _profilePhotoBase64,
          onPhotoBase64Changed: (photoBase64) {
            if (mounted) setState(() => _profilePhotoBase64 = photoBase64);
          },
        ),
      ),
    );
  }

  List<WatchlistEntry> get _filteredTitles {
    final catalogTitles = _catalogTitles;
    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return catalogTitles;
    return catalogTitles
        .where((title) => title.title.toLowerCase().contains(query))
        .toList();
  }

  List<WatchlistEntry> get _catalogTitles {
    return widget.titles;
  }

  WatchlistEntry? get _currentlyStreaming {
    if (!_showContinueWatching) return null;
    for (final title in widget.allTitles) {
      if (title.status == 'Streaming') return title;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final streamingTitle = _currentlyStreaming;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: _HomeHeader(
              profilePhotoBase64: _profilePhotoBase64,
              onProfileTap: _openProfile,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: const TextStyle(color: AppColors.textPrimary),
              decoration: InputDecoration(
                hintText: 'Search festival selections, titles, director...',
                hintStyle: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 12,
                ),
                prefixIcon: const Icon(
                  Icons.search,
                  color: AppColors.textMuted,
                  size: 20,
                ),
                suffixIcon: _searchQuery.isEmpty
                    ? const Icon(Icons.tune, color: AppColors.textMuted)
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                        icon: const Icon(
                          Icons.close,
                          color: AppColors.textMuted,
                        ),
                      ),
                filled: true,
                fillColor: AppColors.surfaceLow,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: ChoiceChip(
                label: Text('All Titles  ${widget.allTitles.length}'),
                selected: widget.filter == 'All Titles',
                onSelected: (_) => widget.onFilterChanged('All Titles'),
                showCheckmark: false,
                backgroundColor: AppColors.surface,
                selectedColor: AppColors.surface,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                labelStyle: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 5),
              ),
            ),
          ),
        ),
        if (streamingTitle != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: _CurrentlyStreamingCard(
                title: streamingTitle,
                onTap: () => widget.onOpenDetails(streamingTitle),
                onDismiss: () => setState(() => _showContinueWatching = false),
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
            child: _SectionHeading(
              title: _searchQuery.isEmpty
                  ? 'EXPLORE / TRENDING'
                  : 'Search Results',
              action: _searchQuery.isEmpty
                  ? TextButton(
                      onPressed: _openExplore,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('See All'),
                          const SizedBox(width: 2),
                          const Icon(Icons.chevron_right, size: 15),
                        ],
                      ),
                    )
                  : null,
            ),
          ),
        ),
        SliverToBoxAdapter(child: _buildDiscoveryRail()),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: _SectionHeading(
              title: 'Watchlist Catalog',
              trailing: Text(
                '${widget.allTitles.length} selections',
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        if (_filteredTitles.isEmpty && widget.allTitles.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
              child: _EmptyCatalog(onAdd: widget.onAdd),
            ),
          )
        else if (_filteredTitles.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 36),
              child: _NoCatalogMatches(),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate((context, index) {
                final title = _filteredTitles[index];
                return _WatchlistPosterCard(
                  title: title,
                  onTap: () => widget.onOpenDetails(title),
                );
              }, childCount: _filteredTitles.length),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 10,
                mainAxisSpacing: 14,
                childAspectRatio: 0.53,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDiscoveryRail() {
    if (_searchQuery.isNotEmpty) return _buildSearchResultsRail();

    return FutureBuilder<List<WatchlistEntry>>(
      future: _discoveryFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const SizedBox(
            height: 236,
            child: Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
          );
        }
        if (snapshot.hasError) {
          return SizedBox(
            height: 236,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Could not load TMDB discovery: ${snapshot.error}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() => _discoveryFuture = _fetchDiscovery());
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final titles = snapshot.data ?? const <WatchlistEntry>[];
        if (titles.isEmpty) {
          return const SizedBox(
            height: 236,
            child: Center(
              child: Text(
                'No catalog titles found.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
            ),
          );
        }

        final railTitles = titles.take(6).toList();
        return SizedBox(
          height: 267,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: railTitles.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final title = railTitles[index];
              return _DiscoveryPosterCard(
                title: title,
                isSaved: _isAlreadySaved(title),
                isSaving: _savingEntryIds.contains(title.entryId),
                onTap: () => widget.onOpenDetails(title),
                onSave: () => _saveTitle(title),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildSearchResultsRail() {
    if (_isSearching) {
      return const SizedBox(
        height: 236,
        child: Center(
          child: CircularProgressIndicator(color: AppColors.accent),
        ),
      );
    }
    if (_searchError != null) {
      return SizedBox(
        height: 236,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Could not search TMDB.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12),
              ),
              TextButton(
                onPressed: () {
                  final version = ++_searchVersion;
                  setState(() {
                    _isSearching = true;
                    _searchError = null;
                  });
                  _searchTitles(_searchQuery, version);
                },
                child: const Text('Try again'),
              ),
            ],
          ),
        ),
      );
    }
    if (_searchResults.isEmpty) {
      return const SizedBox(
        height: 236,
        child: Center(
          child: Text(
            'No TMDB titles found.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ),
      );
    }

    return SizedBox(
      height: 267,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        scrollDirection: Axis.horizontal,
        itemCount: _searchResults.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final title = _searchResults[index];
          return _DiscoveryPosterCard(
            title: title,
            isSaved: _isAlreadySaved(title),
            isSaving: _savingEntryIds.contains(title.entryId),
            onTap: () => widget.onOpenDetails(title),
            onSave: () => _saveTitle(title),
          );
        },
      ),
    );
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.profilePhotoBase64,
    required this.onProfileTap,
  });

  final String? profilePhotoBase64;
  final VoidCallback onProfileTap;

  @override
  Widget build(BuildContext context) {
    Uint8List? profilePhotoBytes;
    if (profilePhotoBase64?.isNotEmpty ?? false) {
      try {
        profilePhotoBytes = base64Decode(profilePhotoBase64!);
      } on FormatException {
        profilePhotoBytes = null;
      }
    }

    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
          ),
          child: const Icon(
            Icons.movie_creation_outlined,
            color: AppColors.accent,
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'ReelList',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        const Spacer(),
        Tooltip(
          message: 'Profile',
          child: InkWell(
            onTap: onProfileTap,
            customBorder: const CircleBorder(),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surface,
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
              ),
              clipBehavior: Clip.antiAlias,
              child: profilePhotoBytes == null
                  ? const Icon(Icons.person_outline, color: AppColors.accent)
                  : Image.memory(
                      profilePhotoBytes,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.person_outline,
                        color: AppColors.accent,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.action, this.trailing});

  final String title;
  final Widget? action;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 17,
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 13,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
        ),
        ?trailing,
        ?action,
      ],
    );
  }
}

class _CurrentlyStreamingCard extends StatelessWidget {
  const _CurrentlyStreamingCard({
    required this.title,
    required this.onTap,
    required this.onDismiss,
  });

  final WatchlistEntry title;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
        child: Column(
          children: [
            Row(
              children: [
                const Icon(Icons.timelapse, color: AppColors.accent, size: 16),
                const SizedBox(width: 7),
                const Expanded(
                  child: Text(
                    'HAVE YOU FINISHED WATCHING THIS?',
                    style: TextStyle(
                      color: AppColors.accent,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss reminder',
                  onPressed: onDismiss,
                  icon: const Icon(Icons.close, size: 15),
                  color: AppColors.textMuted,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 28,
                    height: 28,
                  ),
                ),
              ],
            ),
            InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.only(top: 2, bottom: 2),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: 44,
                        height: 62,
                        child: PosterImage(
                          url: title.posterUrl ?? '',
                          title: title.title,
                          base64Data: title.posterBase64,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${title.screeningFormat ?? title.mediaType} · Streaming',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 10,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'Streaming',
                      style: TextStyle(color: AppColors.textMuted, fontSize: 9),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiscoveryPosterCard extends StatelessWidget {
  const _DiscoveryPosterCard({
    required this.title,
    required this.isSaved,
    required this.isSaving,
    required this.onTap,
    required this.onSave,
  });

  final WatchlistEntry title;
  final bool isSaved;
  final bool isSaving;
  final VoidCallback onTap;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 132,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: Material(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(13),
                    child: InkWell(
                      onTap: onTap,
                      borderRadius: BorderRadius.circular(13),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(13),
                        child: PosterImage(
                          url: title.posterUrl ?? '',
                          title: title.title,
                          base64Data: title.posterBase64,
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: PosterTag(label: title.mediaType.toUpperCase()),
                ),
                Positioned(
                  top: 3,
                  right: 3,
                  child: IconButton(
                    tooltip: isSaved ? 'Already saved' : 'Add to watchlist',
                    onPressed: isSaved || isSaving ? null : onSave,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.72),
                      foregroundColor: isSaved
                          ? AppColors.accent
                          : Colors.white,
                    ),
                    icon: isSaving
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            isSaved
                                ? Icons.bookmark
                                : Icons.bookmark_add_outlined,
                            size: 19,
                          ),
                  ),
                ),
                Positioned(
                  bottom: 8,
                  left: 8,
                  child: _RatingBadge(rating: title.tmdbRating),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textPrimary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${title.releaseDate?.year ?? '—'} · ${title.mediaType}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

class _WatchlistPosterCard extends StatelessWidget {
  const _WatchlistPosterCard({required this.title, required this.onTap});

  final WatchlistEntry title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final rating = title.rating ?? title.tmdbRating;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: PosterImage(
                      url: title.posterUrl ?? '',
                      title: title.title,
                      base64Data: title.posterBase64,
                    ),
                  ),
                ),
                Positioned(
                  top: 6,
                  left: 6,
                  child: PosterTag(label: title.mediaType.toUpperCase()),
                ),
                if (rating != null)
                  Positioned(
                    bottom: 6,
                    left: 6,
                    child: _RatingBadge(rating: rating),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title.title,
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
            '${title.status} · ${title.releaseDate?.year ?? '—'}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 9),
          ),
        ],
      ),
    );
  }
}

class _RatingBadge extends StatelessWidget {
  const _RatingBadge({required this.rating});

  final double? rating;

  @override
  Widget build(BuildContext context) {
    if (rating == null) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.star, color: AppColors.accent, size: 12),
            const SizedBox(width: 3),
            Text(
              rating!.toStringAsFixed(1),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCatalog extends StatelessWidget {
  const _EmptyCatalog({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.local_movies_outlined,
            color: AppColors.accent,
            size: 28,
          ),
          const SizedBox(height: 8),
          const Text(
            'Your watchlist is empty.',
            style: TextStyle(color: AppColors.textPrimary),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add),
            label: const Text('Add a custom entry'),
          ),
        ],
      ),
    );
  }
}

class _NoCatalogMatches extends StatelessWidget {
  const _NoCatalogMatches();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Text(
        'No saved titles match this filter.',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textMuted),
      ),
    );
  }
}
