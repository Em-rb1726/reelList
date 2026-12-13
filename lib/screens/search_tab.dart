import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../services/tmdb_service.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';

class SearchTab extends StatefulWidget {
  const SearchTab({
    super.key,
    required this.onOpenDetails,
    required this.onAdd,
    this.tmdbService,
    this.firestoreService,
  });

  final ValueChanged<WatchlistEntry> onOpenDetails;
  final ValueChanged<String?> onAdd;
  final TmdbService? tmdbService;
  final WatchlistStore? firestoreService;

  @override
  State<SearchTab> createState() => _SearchTabState();
}

class _SearchTabState extends State<SearchTab> {
  final _queryController = TextEditingController();
  final _savingKeys = <String>{};
  final _savedStatuses = <String, String>{};
  Timer? _debounce;
  late final TmdbService _tmdbService;
  late final WatchlistStore _firestoreService;
  late final bool _ownsTmdbService;
  List<WatchlistEntry> _results = const [];
  String _query = '';
  Object? _searchError;
  Object? _savedLookupError;
  bool _isSearching = false;
  bool _isCheckingSaved = false;
  int _searchVersion = 0;

  TmdbService get _tmdb => _tmdbService;
  WatchlistStore get _firestore => _firestoreService;

  @override
  void initState() {
    super.initState();
    _tmdbService = widget.tmdbService ?? TmdbService();
    _firestoreService = widget.firestoreService ?? FirestoreService();
    _ownsTmdbService = widget.tmdbService == null;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    if (_ownsTmdbService) _tmdbService.close();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    final version = ++_searchVersion;
    setState(() {
      _query = query;
      _results = const [];
      _savedStatuses.clear();
      _searchError = null;
      _savedLookupError = null;
      _isSearching = query.isNotEmpty;
      _isCheckingSaved = false;
    });

    if (query.isEmpty) return;
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _performSearch(query, version),
    );
  }

  Future<void> _performSearch(String query, int version) async {
    try {
      final response = await _tmdb.searchMulti(query);
      final results = TmdbService.entriesFromSearchResponse(response);
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _results = results;
        _isSearching = false;
        _isCheckingSaved = results.isNotEmpty;
      });
      if (results.isNotEmpty) {
        await _checkSavedEntries(results, version);
      }
    } catch (error) {
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _isSearching = false;
        _isCheckingSaved = false;
        _searchError = error;
      });
    }
  }

  String _keyFor(WatchlistEntry entry) => '${entry.mediaType}:${entry.tmdbId}';

  Future<void> _checkSavedEntries(
    List<WatchlistEntry> results,
    int version,
  ) async {
    try {
      final savedEntries = await _firestore.findEntriesByTmdbIds(
        results.map((entry) => entry.tmdbId).whereType<String>(),
      );
      if (!mounted || version != _searchVersion) return;
      final statuses = <String, String>{};
      for (final result in results) {
        for (final saved in savedEntries) {
          if (saved.tmdbId == result.tmdbId &&
              saved.mediaType == result.mediaType) {
            statuses[_keyFor(result)] = saved.status;
            break;
          }
        }
      }
      setState(() {
        _savedStatuses
          ..clear()
          ..addAll(statuses);
        _isCheckingSaved = false;
        _savedLookupError = null;
      });
    } catch (error) {
      if (!mounted || version != _searchVersion) return;
      setState(() {
        _isCheckingSaved = false;
        _savedLookupError = error;
      });
    }
  }

  Future<void> _saveTitle(WatchlistEntry result, String status) async {
    final tmdbId = result.tmdbId;
    if (tmdbId == null || tmdbId.isEmpty) {
      _showMessage('Cannot save a title without its TMDB ID.');
      return;
    }
    final key = _keyFor(result);
    if (_savingKeys.contains(key) ||
        _isCheckingSaved ||
        _savedLookupError != null) {
      return;
    }
    final savedStatus = _savedStatuses[key];
    if (savedStatus != null) {
      _showMessage('Already saved as $savedStatus.');
      return;
    }

    setState(() => _savingKeys.add(key));
    try {
      final savedEntries = await _firestore.findEntriesByTmdbIds([tmdbId]);
      WatchlistEntry? existing;
      for (final entry in savedEntries) {
        if (entry.tmdbId == result.tmdbId &&
            entry.mediaType == result.mediaType) {
          existing = entry;
          break;
        }
      }
      if (existing == null) {
        await _firestore.saveEntry(_withStatus(result, status));
      }
      if (!mounted) return;
      setState(() => _savedStatuses[key] = existing?.status ?? status);
      _showMessage(
        existing == null ? 'Added to your watchlist.' : 'Already saved.',
      );
    } catch (error) {
      if (!mounted) return;
      _showMessage('Could not save ${result.title}: $error');
    } finally {
      if (mounted) setState(() => _savingKeys.remove(key));
    }
  }

  WatchlistEntry _withStatus(WatchlistEntry entry, String status) {
    return WatchlistEntry(
      entryId: entry.entryId,
      catalogId: entry.catalogId,
      tmdbId: entry.tmdbId,
      title: entry.title,
      mediaType: entry.mediaType,
      status: status,
      posterUrl: entry.posterUrl,
      posterBase64: entry.posterBase64,
      synopsis: entry.synopsis,
      releaseDate: entry.releaseDate,
      isManual: entry.isManual,
      backdropUrl: entry.backdropUrl,
      runtimeMinutes: entry.runtimeMinutes,
      director: entry.director,
      tmdbRating: entry.tmdbRating,
      rating: entry.rating,
      reviewNotes: entry.reviewNotes,
      isRewatch: entry.isRewatch,
      containsSpoilers: entry.containsSpoilers,
      watchedDate: entry.watchedDate,
      isFavorite: entry.isFavorite,
      screeningFormat: entry.screeningFormat,
      venue: entry.venue,
      createdAt: entry.createdAt,
      tags: entry.tags,
      reminderEnabled: entry.reminderEnabled,
      reminderDate: entry.reminderDate,
    );
  }

  void _retrySearch() {
    final query = _query.trim();
    if (query.isEmpty) return;
    final version = ++_searchVersion;
    setState(() {
      _isSearching = true;
      _searchError = null;
      _savedLookupError = null;
    });
    _performSearch(query, version);
  }

  void _retrySavedLookup() {
    if (_results.isEmpty) return;
    final version = _searchVersion;
    setState(() {
      _isCheckingSaved = true;
      _savedLookupError = null;
    });
    _checkSavedEntries(_results, version);
  }

  void _clearQuery() {
    _debounce?.cancel();
    _searchVersion++;
    _queryController.clear();
    setState(() {
      _query = '';
      _results = const [];
      _savedStatuses.clear();
      _searchError = null;
      _savedLookupError = null;
      _isSearching = false;
      _isCheckingSaved = false;
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openResult(WatchlistEntry result) {
    final savedStatus = _savedStatuses[_keyFor(result)];
    widget.onOpenDetails(
      savedStatus == null ? result : _withStatus(result, savedStatus),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: const _SearchHeader(),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              _buildSearchField(),
              const SizedBox(height: 10),
              _buildLiveStatus(),
              if (_savedLookupError != null) ...[
                const SizedBox(height: 12),
                _SavedLookupError(
                  error: _savedLookupError!,
                  isRetrying: _isCheckingSaved,
                  onRetry: _retrySavedLookup,
                ),
              ],
              const SizedBox(height: 18),
              ..._buildSearchContent(),
              const SizedBox(height: 16),
              _ManualEntryPrompt(onAdd: widget.onAdd, query: _query),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField() {
    return TextField(
      controller: _queryController,
      onChanged: _onQueryChanged,
      style: const TextStyle(color: AppColors.textPrimary, fontSize: 13),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Search movies & series...',
        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 11),
        prefixIcon: const Icon(Icons.search, color: AppColors.accent, size: 19),
        prefixIconConstraints: const BoxConstraints(minWidth: 42),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear query',
                onPressed: _clearQuery,
                icon: const Icon(Icons.close, size: 17),
                color: AppColors.textMuted,
                visualDensity: VisualDensity.compact,
              ),
        filled: true,
        fillColor: AppColors.surfaceLow,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppColors.accent),
        ),
      ),
    );
  }

  Widget _buildLiveStatus() {
    final count = _isSearching
        ? 'Searching...'
        : _query.isNotEmpty && _searchError == null
        ? '${_results.length} matches'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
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
          const Expanded(
            child: Text(
              'LIVE TMDB LOOKUP ENABLED',
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
          ),
          if (count.isNotEmpty)
            Text(
              count,
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildSearchContent() {
    if (_query.isEmpty) {
      return const [
        _SearchMessage(
          icon: Icons.search,
          title: 'Search the TMDB catalog',
          message: 'Find movies and series by title or TMDB ID.',
        ),
      ];
    }
    if (_isSearching) {
      return const [
        _SearchMessage(
          isLoading: true,
          title: 'Searching TMDB',
          message: 'Looking for matching movies and series...',
        ),
      ];
    }
    if (_searchError != null) {
      return [
        _SearchMessage(
          icon: Icons.cloud_off_outlined,
          title: 'Search failed',
          message: 'Could not search TMDB: $_searchError',
          actionLabel: 'Try again',
          onAction: _retrySearch,
        ),
      ];
    }
    if (_results.isEmpty) {
      return [
        _SearchMessage(
          icon: Icons.local_movies_outlined,
          title: 'No matches found',
          message: 'No TMDB titles matched “${_query.trim()}”.',
        ),
      ];
    }

    return [
      _FeaturedSearchResult(
        title: _results.first,
        savedStatus: _savedStatuses[_keyFor(_results.first)],
        isSaving: _savingKeys.contains(_keyFor(_results.first)),
        isCheckingSaved: _isCheckingSaved,
        isSaveEnabled: _savedLookupError == null,
        onOpen: () => _openResult(_results.first),
        onSave: (status) => _saveTitle(_results.first, status),
      ),
      for (final result in _results.skip(1))
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _CompactSearchResult(
            title: result,
            savedStatus: _savedStatuses[_keyFor(result)],
            isSaving: _savingKeys.contains(_keyFor(result)),
            isCheckingSaved: _isCheckingSaved,
            isSaveEnabled: _savedLookupError == null,
            onOpen: () => _openResult(result),
            onSave: () => _saveTitle(result, 'Want to Watch'),
          ),
        ),
    ];
  }
}

class _SearchHeader extends StatelessWidget {
  const _SearchHeader();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
          ),
          child: const Icon(
            Icons.calendar_month_outlined,
            color: AppColors.accent,
            size: 19,
          ),
        ),
        const SizedBox(width: 8),
        RichText(
          text: const TextSpan(
            style: TextStyle(
              color: AppColors.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
            children: [
              TextSpan(text: 'Reel'),
              TextSpan(
                text: 'List',
                style: TextStyle(color: AppColors.accent),
              ),
              TextSpan(
                text: '.',
                style: TextStyle(color: AppColors.accent),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SearchMessage extends StatelessWidget {
  const _SearchMessage({
    this.icon,
    required this.title,
    required this.message,
    this.isLoading = false,
    this.actionLabel,
    this.onAction,
  });

  final IconData? icon;
  final String title;
  final String message;
  final bool isLoading;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        children: [
          if (isLoading)
            const CircularProgressIndicator(color: AppColors.accent)
          else
            Icon(icon, color: AppColors.accent, size: 27),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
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
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 11,
              height: 1.4,
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}

class _FeaturedSearchResult extends StatelessWidget {
  const _FeaturedSearchResult({
    required this.title,
    required this.savedStatus,
    required this.isSaving,
    required this.isCheckingSaved,
    required this.isSaveEnabled,
    required this.onOpen,
    required this.onSave,
  });

  final WatchlistEntry title;
  final String? savedStatus;
  final bool isSaving;
  final bool isCheckingSaved;
  final bool isSaveEnabled;
  final VoidCallback onOpen;
  final ValueChanged<String> onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: InkWell(
              onTap: onOpen,
              borderRadius: BorderRadius.circular(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _PosterFrame(title: title, width: 74, height: 110),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ResultMetadata(title: title, featured: true),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            decoration: const BoxDecoration(
              color: AppColors.surfaceLow,
              border: Border(top: BorderSide(color: Color(0x1AFFFFFF))),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'ADD TO SHELF',
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                        ),
                      ),
                    ),
                    if (isCheckingSaved)
                      const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          color: AppColors.accent,
                          strokeWidth: 2,
                        ),
                      )
                    else if (savedStatus != null)
                      _SavedTag(status: savedStatus!),
                    if (savedStatus == null && !isCheckingSaved) ...[
                      const Icon(Icons.bolt, color: AppColors.accent, size: 13),
                      const SizedBox(width: 3),
                      const Text(
                        'Quick tap',
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                if (savedStatus != null)
                  _SavedStatusButton(status: savedStatus!)
                else
                  Row(
                    children: [
                      Expanded(
                        child: _SaveButton(
                          label: 'Want',
                          icon: Icons.bookmark_add_outlined,
                          isLoading: isSaving,
                          isEnabled: !isCheckingSaved && isSaveEnabled,
                          onPressed: () => onSave('Want to Watch'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _SaveButton(
                          label: 'Owned',
                          icon: Icons.verified_outlined,
                          isLoading: isSaving,
                          isEnabled: !isCheckingSaved && isSaveEnabled,
                          onPressed: () => onSave('Owned'),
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

class _CompactSearchResult extends StatelessWidget {
  const _CompactSearchResult({
    required this.title,
    required this.savedStatus,
    required this.isSaving,
    required this.isCheckingSaved,
    required this.isSaveEnabled,
    required this.onOpen,
    required this.onSave,
  });

  final WatchlistEntry title;
  final String? savedStatus;
  final bool isSaving;
  final bool isCheckingSaved;
  final bool isSaveEnabled;
  final VoidCallback onOpen;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onOpen,
            borderRadius: BorderRadius.circular(7),
            child: _PosterFrame(title: title, width: 38, height: 52),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              onTap: onOpen,
              child: _ResultMetadata(title: title, compact: true),
            ),
          ),
          const SizedBox(width: 8),
          if (savedStatus != null)
            _SavedTag(status: savedStatus!)
          else
            OutlinedButton.icon(
              onPressed: isCheckingSaved || isSaving || !isSaveEnabled
                  ? null
                  : onSave,
              icon: isSaving
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.add, size: 15),
              label: Text(isCheckingSaved ? '...' : 'Add'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textPrimary,
                side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                visualDensity: VisualDensity.compact,
              ),
            ),
        ],
      ),
    );
  }
}

class _PosterFrame extends StatelessWidget {
  const _PosterFrame({
    required this.title,
    required this.width,
    required this.height,
  });

  final WatchlistEntry title;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PosterImage(
              url: title.posterUrl ?? '',
              title: title.title,
              base64Data: title.posterBase64,
            ),
            Positioned(
              top: 5,
              left: 5,
              child: PosterTag(label: title.mediaType.toUpperCase()),
            ),
            if (title.tmdbRating != null)
              Positioned(
                right: 4,
                bottom: 4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.82),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.star,
                          color: AppColors.accent,
                          size: 11,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          title.tmdbRating!.toStringAsFixed(1),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ResultMetadata extends StatelessWidget {
  const _ResultMetadata({
    required this.title,
    this.featured = false,
    this.compact = false,
  });

  final WatchlistEntry title;
  final bool featured;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final year = title.releaseDate?.year;
    final releaseDate = _formatReleaseDate(title.releaseDate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: compact
          ? MainAxisAlignment.center
          : MainAxisAlignment.start,
      children: [
        Text(
          title.title,
          maxLines: featured ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: featured ? 16 : 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        if (featured)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 2,
            children: [
              if (year != null)
                Text(
                  '$year',
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              if (releaseDate != null)
                Text(
                  '· $releaseDate',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9,
                  ),
                ),
              Text(
                '· TMDB ${title.tmdbId}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 8),
              ),
            ],
          )
        else
          Text(
            releaseDate ?? (year == null ? title.mediaType : '$year'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 9),
          ),
        if (featured && title.director?.isNotEmpty == true) ...[
          const SizedBox(height: 5),
          Row(
            children: [
              const Icon(
                Icons.movie_outlined,
                color: AppColors.accent,
                size: 12,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  'Dir. ${title.director}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9,
                  ),
                ),
              ),
            ],
          ),
        ],
        if (featured && title.synopsis?.isNotEmpty == true) ...[
          const SizedBox(height: 6),
          Text(
            title.synopsis!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 9,
              height: 1.3,
            ),
          ),
        ],
      ],
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.isEnabled,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool isLoading;
  final bool isEnabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: isEnabled && !isLoading ? onPressed : null,
      icon: isLoading
          ? const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accent,
              ),
            )
          : Icon(icon, size: 15),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _SavedTag extends StatelessWidget {
  const _SavedTag({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        child: Text(
          'SAVED · $status',
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 8,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _SavedStatusButton extends StatelessWidget {
  const _SavedStatusButton({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: null,
        icon: const Icon(Icons.bookmark_added_outlined, size: 16),
        label: Text('Already in watchlist · $status'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.accent,
          disabledForegroundColor: AppColors.accent,
          side: BorderSide(color: AppColors.accent.withValues(alpha: 0.25)),
          padding: const EdgeInsets.symmetric(vertical: 9),
        ),
      ),
    );
  }
}

class _SavedLookupError extends StatelessWidget {
  const _SavedLookupError({
    required this.error,
    required this.isRetrying,
    required this.onRetry,
  });

  final Object error;
  final bool isRetrying;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.accent),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'Could not check saved titles: $error',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 10),
            ),
          ),
          TextButton(
            onPressed: isRetrying ? null : onRetry,
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _ManualEntryPrompt extends StatelessWidget {
  const _ManualEntryPrompt({required this.onAdd, required this.query});

  final ValueChanged<String?> onAdd;
  final String query;

  @override
  Widget build(BuildContext context) {
    final title = query.isEmpty ? null : query;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(17),
      child: InkWell(
        onTap: () => onAdd(title),
        borderRadius: BorderRadius.circular(17),
        child: Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
          ),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceLow,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(Icons.edit_note, color: AppColors.accent),
                  ),
                  const SizedBox(width: 11),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Can't find it? Add manually",
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Adds a custom title with is_manual: true to your personal watchlist.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 9,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward, color: AppColors.textMuted),
                ],
              ),
              const SizedBox(height: 13),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => onAdd(title),
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('Create Custom Entry'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? _formatReleaseDate(DateTime? date) {
  if (date == null) return null;
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}
