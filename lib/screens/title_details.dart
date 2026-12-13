import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../services/tmdb_service.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';
import 'edit_entry.dart';

class TitleDetailsSheet extends StatefulWidget {
  const TitleDetailsSheet({
    super.key,
    required this.title,
    this.tmdbService,
    this.watchlistStore,
    this.readOnly = false,
  });

  final WatchlistEntry title;
  final TmdbService? tmdbService;
  final WatchlistStore? watchlistStore;
  final bool readOnly;

  @override
  State<TitleDetailsSheet> createState() => _TitleDetailsSheetState();
}

Widget _heroMetadata(String text) {
  return Text(
    text,
    style: const TextStyle(
      color: Colors.white,
      fontSize: 10,
      fontWeight: FontWeight.w600,
      shadows: [Shadow(color: Colors.black, blurRadius: 5)],
    ),
  );
}

class _TitleDetailsSheetState extends State<TitleDetailsSheet> {
  static const _tagSuggestions = ['Must Watch in IMAX', 'Cinephile Club'];
  static const _statuses = ['Want to Watch', 'Watching', 'Completed'];
  static const _removeAction = '__remove_from_watchlist__';

  final _scrollController = ScrollController();
  final _releaseKey = GlobalKey();
  late final TextEditingController _notesController;
  late WatchlistEntry _entry;
  TmdbService? _tmdbService;
  Map<String, dynamic>? _details;
  Object? _detailsError;
  Object? _watchlistError;
  bool _isLoading = false;
  bool _ownsTmdbService = false;
  bool _isSaved = false;
  bool _isSaving = false;
  final NotificationService _notificationService = NotificationService.instance;

  @override
  void initState() {
    super.initState();
    _entry = widget.title;
    _notesController = TextEditingController(text: _entry.reviewNotes ?? '');
    unawaited(_checkWatchlist());

    final tmdbId = int.tryParse(_entry.tmdbId ?? '');
    final mediaType = _entry.mediaType.toLowerCase();
    if (_entry.isManual ||
        tmdbId == null ||
        tmdbId <= 0 ||
        (mediaType != 'movie' && mediaType != 'series' && mediaType != 'tv')) {
      return;
    }

    _tmdbService = widget.tmdbService ?? TmdbService();
    _ownsTmdbService = widget.tmdbService == null;
    _isLoading = true;
    unawaited(_fetchDetails(tmdbId, mediaType));
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _notesController.dispose();
    if (_ownsTmdbService) _tmdbService?.close();
    super.dispose();
  }

  Future<void> _checkWatchlist() async {
    final store = widget.watchlistStore;
    if (store == null || widget.readOnly) return;
    try {
      final entries = await store.watchlistEntries().first;
      if (!mounted) return;
      setState(() {
        _isSaved = entries.any((entry) => entry.entryId == _entry.entryId);
        _watchlistError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _watchlistError = error);
    }
  }

  Future<void> _fetchDetails(int tmdbId, String mediaType) async {
    try {
      final details = mediaType == 'movie'
          ? await _tmdbService!.getMovieDetails(tmdbId)
          : await _tmdbService!.getTvDetails(tmdbId);
      if (!mounted) return;
      setState(() {
        _details = details;
        _entry = _entryWithRemoteDetails(details);
        _notesController.text = _entry.reviewNotes ?? '';
        _detailsError = null;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _detailsError = error;
        _isLoading = false;
      });
    }
  }

  WatchlistEntry _entryWithRemoteDetails(Map<String, dynamic> details) {
    final backdrop = _imageUrl(details['backdrop_path'], 'w1280');
    final overview = details['overview'];
    final runtime = _movieRuntime(details) ?? _tvRuntime(details);
    final director = _directorFromDetails(details);
    final tmdbRating = details['vote_average'];
    return WatchlistEntry(
      entryId: _entry.entryId,
      catalogId: _entry.catalogId,
      tmdbId: _entry.tmdbId,
      title: _entry.title,
      mediaType: _entry.mediaType,
      status: _entry.status,
      posterUrl: _entry.posterUrl,
      posterBase64: _entry.posterBase64,
      synopsis: overview is String && overview.trim().isNotEmpty
          ? overview.trim()
          : _entry.synopsis,
      releaseDate: _dateFromDetails(details) ?? _entry.releaseDate,
      isManual: _entry.isManual,
      backdropUrl: backdrop ?? _entry.backdropUrl,
      runtimeMinutes: runtime ?? _entry.runtimeMinutes,
      director: director ?? _entry.director,
      tmdbRating: tmdbRating is num ? tmdbRating.toDouble() : _entry.tmdbRating,
      rating: _entry.rating,
      reviewNotes: _entry.reviewNotes,
      isRewatch: _entry.isRewatch,
      containsSpoilers: _entry.containsSpoilers,
      watchedDate: _entry.watchedDate,
      isFavorite: _entry.isFavorite,
      screeningFormat: _entry.screeningFormat,
      venue: _entry.venue,
      createdAt: _entry.createdAt,
      tags: _entry.tags,
      reminderEnabled: _entry.reminderEnabled,
      reminderDate: _entry.reminderDate,
    );
  }

  Future<void> _retryDetails() async {
    final tmdbId = int.tryParse(_entry.tmdbId ?? '');
    if (tmdbId == null || _tmdbService == null) return;
    setState(() {
      _isLoading = true;
      _detailsError = null;
    });
    await _fetchDetails(tmdbId, _entry.mediaType.toLowerCase());
  }

  String? get _overview {
    final remote = _details?['overview'];
    if (remote is String && remote.trim().isNotEmpty) return remote.trim();
    final local = _entry.synopsis;
    return local?.trim().isNotEmpty == true ? local!.trim() : null;
  }

  String? get _tagline {
    final value = _details?['tagline'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  double? get _tmdbRating {
    final value = _details?['vote_average'];
    return value is num ? value.toDouble() : _entry.tmdbRating;
  }

  DateTime? get _releaseDate =>
      _dateFromDetails(_details ?? const {}) ?? _entry.releaseDate;

  bool get _isMovie => _entry.mediaType.toLowerCase() == 'movie';

  String? get _runtimeLabel {
    final minutes = _isMovie
        ? _movieRuntime(_details ?? const {}) ?? _entry.runtimeMinutes
        : _tvRuntime(_details ?? const {}) ?? _entry.runtimeMinutes;
    if (_isMovie) return _formatRuntime(minutes);

    final seasons = _details?['number_of_seasons'];
    final episodes = _details?['number_of_episodes'];
    final parts = <String>[];
    if (seasons is num && seasons > 0) {
      final count = seasons.toInt();
      parts.add('$count ${count == 1 ? 'season' : 'seasons'}');
    }
    if (episodes is num && episodes > 0) {
      final count = episodes.toInt();
      parts.add('$count ${count == 1 ? 'episode' : 'episodes'}');
    }
    if (parts.isNotEmpty) return parts.join(' · ');
    return minutes == null ? null : '${minutes}m / episode';
  }

  String? get _contentRating =>
      _isMovie ? _movieCertification : _tvCertification;

  String? get _movieCertification {
    final releaseDates = _asMap(_details?['release_dates']);
    final results = _asList(releaseDates?['results']);
    final preferred = _preferredCountryRecords(results);
    for (final country in preferred) {
      for (final release in _asList(country['release_dates'])) {
        final certification = _asMap(release)?['certification'];
        if (certification is String && certification.trim().isNotEmpty) {
          return certification.trim();
        }
      }
    }
    return null;
  }

  String? get _tvCertification {
    final ratings = _asMap(_details?['content_ratings']);
    final results = _asList(ratings?['results']);
    for (final country in _preferredCountryRecords(results)) {
      final rating = country['rating'];
      if (rating is String && rating.trim().isNotEmpty) return rating.trim();
    }
    return null;
  }

  List<Map<String, dynamic>> _preferredCountryRecords(List<Object?> records) {
    final byCountry = <String, Map<String, dynamic>>{};
    for (final value in records) {
      final record = _asMap(value);
      final iso = record?['iso_3166_1'];
      if (record != null && iso is String) byCountry[iso] = record;
    }
    return [
      if (byCountry.containsKey('PH')) byCountry['PH']!,
      if (byCountry.containsKey('US')) byCountry['US']!,
      for (final record in byCountry.entries)
        if (record.key != 'PH' && record.key != 'US') record.value,
    ];
  }

  String? get _productionStatus {
    final value = _details?['status'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  List<String> get _genres {
    final rawGenres = _asList(_details?['genres']);
    return rawGenres
        .map((item) => _asMap(item)?['name'])
        .whereType<String>()
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
  }

  Map<String, dynamic>? get _providerRegion {
    final providers = _asMap(_details?['watch/providers']);
    final results = _asMap(providers?['results']);
    if (results == null || results.isEmpty) return null;
    for (final country in const ['PH', 'US']) {
      final region = _asMap(results[country]);
      if (region != null && _hasProviderListings(region)) return region;
    }
    return _asMap(results['PH']) ??
        _asMap(results['US']) ??
        _asMap(results.values.first);
  }

  String get _providerCountry {
    final results = _asMap(_asMap(_details?['watch/providers'])?['results']);
    if (results == null || results.isEmpty) return 'PH';
    for (final country in const ['PH', 'US']) {
      final region = _asMap(results[country]);
      if (region != null && _hasProviderListings(region)) return country;
    }
    if (results.containsKey('PH')) return 'PH';
    if (results.containsKey('US')) return 'US';
    return results.keys.first;
  }

  bool _hasProviderListings(Map<String, dynamic> region) {
    return [
      'flatrate',
      'rent',
      'buy',
      'free',
      'ads',
    ].any((key) => _asList(region[key]).isNotEmpty);
  }

  List<Map<String, dynamic>> _providers(String category) {
    return _asList(_providerRegion?[category])
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  List<Map<String, dynamic>> get _creatives {
    final credits = _asMap(_details?['credits']);
    final cast = _asList(credits?['cast'])
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .take(8)
        .toList();
    return cast;
  }

  String? get _directorName => _directorFromDetails(_details ?? const {});

  String? _directorFromDetails(Map<String, dynamic> details) {
    if (!_isMovie) {
      final creators = _asList(details['created_by'])
          .map(_asMap)
          .whereType<Map<String, dynamic>>();
      for (final creator in creators) {
        final name = creator['name'];
        if (name is String && name.trim().isNotEmpty) return name.trim();
      }
    }
    final crew = _asList(_asMap(details['credits'])?['crew']);
    for (final person in crew) {
      final data = _asMap(person);
      if (data?['job'] == 'Director' && data?['name'] is String) {
        return (data!['name'] as String).trim();
      }
    }
    return _entry.director;
  }

  String? get _backdropUrl {
    final remote = _imageUrl(_details?['backdrop_path'], 'w1280');
    return remote ?? _entry.backdropUrl ?? _entry.posterUrl;
  }

  WatchlistEntry _copyEntry({
    String? status,
    double? rating,
    String? reviewNotes,
    List<String>? tags,
    bool? reminderEnabled,
    DateTime? reminderDate,
    bool clearReminderDate = false,
    DateTime? watchedDate,
  }) {
    return WatchlistEntry(
      entryId: _entry.entryId,
      catalogId: _entry.catalogId,
      tmdbId: _entry.tmdbId,
      title: _entry.title,
      mediaType: _entry.mediaType,
      status: status ?? _entry.status,
      posterUrl: _entry.posterUrl,
      posterBase64: _entry.posterBase64,
      synopsis: _entry.synopsis,
      releaseDate: _entry.releaseDate,
      isManual: _entry.isManual,
      backdropUrl: _entry.backdropUrl,
      runtimeMinutes: _entry.runtimeMinutes,
      director: _entry.director,
      tmdbRating: _entry.tmdbRating,
      rating: rating ?? _entry.rating,
      reviewNotes: reviewNotes ?? _entry.reviewNotes,
      isRewatch: _entry.isRewatch,
      containsSpoilers: _entry.containsSpoilers,
      watchedDate: watchedDate ?? _entry.watchedDate,
      isFavorite: _entry.isFavorite,
      screeningFormat: _entry.screeningFormat,
      venue: _entry.venue,
      createdAt: _entry.createdAt,
      tags: tags ?? _entry.tags,
      reminderEnabled: reminderEnabled ?? _entry.reminderEnabled,
      reminderDate: clearReminderDate
          ? null
          : reminderDate ?? _entry.reminderDate,
    );
  }

  Future<void> _saveLocalUpdate(
    WatchlistEntry updated, {
    required String successMessage,
  }) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final store = widget.watchlistStore;
      if (store != null) await store.saveEntry(updated);
      if (!mounted) return;
      setState(() {
        _entry = updated;
        _notesController.text = updated.reviewNotes ?? '';
        if (store != null) _isSaved = true;
      });
      _showMessage(
        store == null
            ? '$successMessage (saved for this session)'
            : successMessage,
      );
    } catch (error) {
      if (mounted) _showMessage('Could not save your changes: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveRating(double value) {
    return _saveLocalUpdate(
      _copyEntry(rating: value),
      successMessage: 'Rating saved.',
    );
  }

  Future<void> _saveNotes() async {
    final notes = await showDialog<String>(
      context: context,
      builder: (context) => _TextEntryDialog(
        title: 'Personal notes',
        initialText: _entry.reviewNotes ?? '',
        hint: 'Add a note about this title...',
        saveLabel: 'Save Notes',
        minLines: 3,
        maxLines: 7,
      ),
    );
    if (notes == null || !mounted) return;
    await _saveLocalUpdate(
      _copyEntry(reviewNotes: notes),
      successMessage: 'Personal notes saved.',
    );
  }

  Future<void> _toggleTag(String tag) async {
    final tags = Set<String>.from(_entry.tags);
    if (!tags.add(tag)) tags.remove(tag);
    await _saveLocalUpdate(
      _copyEntry(tags: tags.toList()..sort()),
      successMessage: 'Tags updated.',
    );
  }

  Future<void> _addTag() async {
    final tag = await showDialog<String>(
      context: context,
      builder: (context) => const _TextEntryDialog(
        title: 'Add a tag',
        hint: 'e.g. Date night',
        saveLabel: 'Add Tag',
        maxLength: 32,
        textCapitalization: TextCapitalization.words,
      ),
    );
    final normalizedTag = tag?.trim();
    if (normalizedTag == null || normalizedTag.isEmpty || !mounted) return;
    if (_entry.tags.contains(normalizedTag)) {
      _showMessage('That tag is already on this title.');
      return;
    }
    await _saveLocalUpdate(
      _copyEntry(tags: [..._entry.tags, normalizedTag]),
      successMessage: 'Tag added.',
    );
  }

  Future<void> _toggleReminder() async {
    if (_isSaving) return;
    if (_entry.reminderEnabled) {
      await _updateReminder(
        _copyEntry(reminderEnabled: false, clearReminderDate: true),
        enabled: false,
      );
      return;
    }

    final scheduledDate = await _selectReminderDate();
    if (scheduledDate == null || !mounted) return;
    await _updateReminder(
      _copyEntry(reminderEnabled: true, reminderDate: scheduledDate),
      enabled: true,
    );
  }

  Future<DateTime?> _selectReminderDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final releaseDate = _releaseDate;
    final releaseDay = releaseDate == null
        ? null
        : DateTime(releaseDate.year, releaseDate.month, releaseDate.day);
    final initialDate = releaseDay != null && !releaseDay.isBefore(today)
        ? releaseDay
        : tomorrow;
    final defaultLastDate = DateTime(now.year + 10, 12, 31);
    final lastDate = initialDate.isAfter(defaultLastDate)
        ? initialDate
        : defaultLastDate;

    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDate,
      helpText: 'Choose reminder date',
    );
    if (selectedDate == null || !mounted) return null;

    final nineAm = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      9,
    );
    final isToday =
        selectedDate.year == today.year &&
        selectedDate.month == today.month &&
        selectedDate.day == today.day;
    final timeNow = DateTime.now();
    final initialTime = isToday && !nineAm.isAfter(timeNow)
        ? TimeOfDay.fromDateTime(timeNow.add(const Duration(minutes: 3)))
        : const TimeOfDay(hour: 9, minute: 0);
    final selectedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: 'Choose reminder time',
    );
    if (selectedTime == null) return null;

    final scheduledDate = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );
    if (!scheduledDate.isAfter(DateTime.now())) {
      _showMessage('Choose a reminder time in the future.');
      return null;
    }
    return scheduledDate;
  }

  Future<void> _updateReminder(
    WatchlistEntry updated, {
    required bool enabled,
  }) async {
    final store = widget.watchlistStore;
    if (store == null) {
      _showMessage('Sign in to save release reminders to your account.');
      return;
    }

    setState(() => _isSaving = true);
    var notificationScheduled = false;
    try {
      if (enabled) {
        notificationScheduled = await _notificationService
            .scheduleReleaseReminder(
              entryId: updated.entryId,
              title: updated.title,
              releaseDate: updated.reminderDate!,
            );
      }

      await store.saveEntry(updated);
      if (!mounted) return;
      setState(() {
        _entry = updated;
        _isSaved = true;
      });

      if (!enabled) {
        try {
          await _notificationService.cancelReleaseReminder(updated.entryId);
        } catch (error) {
          if (mounted) {
            _showMessage(
              'Reminder was removed from your account, but its local alert could not be cancelled: $error',
            );
          }
          return;
        }
        _showMessage('Release reminder cancelled.');
      } else if (!_notificationService.isPlatformSupported) {
        _showMessage(
          'Reminder saved to your account. Local alerts will trigger on your mobile device.',
        );
      } else if (notificationScheduled) {
        _showMessage('Release reminder scheduled.');
      } else {
        _showMessage(
          'Reminder saved to your account. Allow notifications on this device to receive a local alert.',
        );
      }
    } catch (error) {
      if (enabled && notificationScheduled) {
        try {
          await _notificationService.cancelReleaseReminder(updated.entryId);
        } catch (cancelError) {
          if (mounted) {
            _showMessage(
              'Could not save reminder ($error) or cancel its alert ($cancelError).',
            );
          }
        }
      }
      if (mounted) _showMessage('Could not update release reminder: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _scheduleTestAlert() async {
    try {
      final scheduled = await _notificationService.scheduleTestReminder(
        _entry.title,
      );
      if (!mounted) return;
      _showMessage(
        scheduled ? 'Test alert scheduled for 5 seconds from now.' : 'Test alert is unavailable here. Reminders are saved to your account and local alerts work on mobile.',
      );
    } catch (error) {
      if (mounted) _showMessage('Could not schedule test alert: $error');
    }
  }

  Future<void> _saveToWatchlist() async {
    final store = widget.watchlistStore;
    if (store == null) {
      _showMessage('Watchlist storage is not available.');
      return;
    }
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await store.saveEntry(_entry);
      if (!mounted) return;
      setState(() => _isSaved = true);
      _showMessage('Added ${_entry.title} to your watchlist.');
    } catch (error) {
      if (mounted) _showMessage('Could not add ${_entry.title}: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showWatchlistActions() async {
    final action = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text('Watchlist status'),
        children: [
          for (final status in _statuses)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, status),
              child: Row(
                children: [
                  Expanded(child: Text(status)),
                  if (status == _entry.status)
                    const Icon(Icons.check, color: AppColors.accent, size: 18),
                ],
              ),
            ),
          const Divider(),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, _removeAction),
            child: const Text(
              'Remove from Watchlist',
              style: TextStyle(color: AppColors.accent),
            ),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == _removeAction) {
      await _removeFromWatchlist();
      return;
    }
    if (action == _entry.status || !_statuses.contains(action)) return;

    final updated = _copyEntry(
      status: action,
      watchedDate: action == 'Completed' ? DateTime.now() : _entry.watchedDate,
    );
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final store = widget.watchlistStore;
      if (store == null) {
        throw StateError('Watchlist storage is not available.');
      }
      if (action == 'Completed' && _entry.status != 'Completed') {
        await store.updateEntry(updated, completedAt: DateTime.now());
      } else {
        await store.saveEntry(updated);
      }
      if (!mounted) return;
      setState(() => _entry = updated);
      _showMessage('Watchlist status changed to $action.');
    } catch (error) {
      if (mounted) _showMessage('Could not update watchlist status: $error');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _removeFromWatchlist() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text('Remove from Watchlist?'),
        content: Text('Remove "${_entry.title}" from your watchlist?'),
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
    final store = widget.watchlistStore;
    if (store == null) {
      _showMessage('Watchlist storage is not available.');
      return;
    }
    try {
      await store.deleteEntry(_entry.entryId);
      if (!mounted) return;
      setState(() => _isSaved = false);
      _showMessage('Removed ${_entry.title} from your watchlist.');
    } catch (error) {
      if (mounted) _showMessage('Could not remove ${_entry.title}: $error');
    }
  }

  Future<void> _editEntry() async {
    final outcome = await showModalBottomSheet<EditEntryOutcome>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLow,
      builder: (context) => EditEntrySheet(
        entry: _entry,
        watchlistStore: widget.watchlistStore ?? FirestoreService(),
      ),
    );
    if (outcome != null && mounted) Navigator.pop(context, outcome);
  }

  Future<void> _scrollToRelease() async {
    final target = _releaseKey.currentContext;
    if (target == null) {
      _showMessage('No release date is available for this title.');
      return;
    }
    await Scrollable.ensureVisible(
      target,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.sizeOf(context);
    return SizedBox(
      height: screenSize.height * 0.94,
      child: Container(
        color: AppColors.background,
        child: SafeArea(
          child: Column(
            children: [
              _buildNavigationBar(),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 850),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildHero(screenSize.width),
                          if (_isLoading) ...[
                            const SizedBox(height: 12),
                            const Row(
                              children: [
                                SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    color: AppColors.accent,
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Loading TMDB details...',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                          if (_detailsError != null) ...[
                            const SizedBox(height: 12),
                            _DetailsLoadError(
                              onRetry: _retryDetails,
                              error: _detailsError!,
                            ),
                          ],
                          if (_tagline != null) ...[
                            const SizedBox(height: 16),
                            Text(
                              _tagline!,
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 14,
                                fontStyle: FontStyle.italic,
                                height: 1.4,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          KeyedSubtree(
                            key: _releaseKey,
                            child: _buildReleaseCards(),
                          ),
                          const SizedBox(height: 14),
                          _buildSynopsisCard(),
                          const SizedBox(height: 14),
                          _buildProvidersCard(),
                          if (!widget.readOnly) ...[
                            const SizedBox(height: 14),
                            _buildRatingAndNotesCard(),
                          ],
                          if (_details != null) ...[
                            const SizedBox(height: 14),
                            _buildCreativesSection(),
                          ],
                          if (_watchlistError != null) ...[
                            const SizedBox(height: 12),
                            Text(
                              'Could not check watchlist status: $_watchlistError',
                              style: const TextStyle(
                                color: AppColors.accent,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (!widget.readOnly) _buildBottomAction(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNavigationBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 12, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close title details',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          ),
          const Expanded(
            child: Text(
              'Title Details',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (!widget.readOnly)
            TextButton.icon(
              onPressed: _editEntry,
              icon: const Icon(Icons.edit_outlined, size: 16),
              label: const Text('Edit Entry'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textMuted,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
          IconButton(
            tooltip: 'Jump to release date',
            onPressed: _scrollToRelease,
            icon: const Icon(
              Icons.calendar_month_outlined,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHero(double viewportWidth) {
    final year = _releaseDate?.year;
    final heroHeight = viewportWidth < 600 ? 255.0 : 360.0;
    final genreLine = _genres.take(3).join(' / ');
    final details = <String?>[
      _contentRating,
      _runtimeLabel,
      _tmdbRating?.toStringAsFixed(1),
      if (!_isMovie) _productionStatus,
    ].whereType<String>().toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: heroHeight,
        child: Stack(
          fit: StackFit.expand,
          children: [
            PosterImage(
              url: _backdropUrl ?? '',
              title: _entry.title,
              base64Data: _entry.posterBase64,
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.03),
                    Colors.black.withValues(alpha: 0.35),
                    Colors.black.withValues(alpha: 0.94),
                  ],
                  stops: const [0, 0.42, 1],
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 18,
              bottom: 17,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: 8,
                    children: [
                      Text(
                        _entry.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.08,
                        ),
                      ),
                      if (year != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(
                            '$year',
                            style: const TextStyle(
                              color: AppColors.accent,
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 4,
                      children: [
                        for (final detail in details) _heroMetadata(detail),
                        if (genreLine.isNotEmpty) ...[
                          for (
                            var index = 0;
                            index < _genres.take(3).length;
                            index++
                          ) ...[
                            if (index > 0) _heroMetadata('/'),
                            _heroMetadata(_genres[index]),
                          ],
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReleaseCards() {
    final releaseDate = _releaseDate;
    final isUpcoming =
        releaseDate != null && releaseDate.isAfter(DateTime.now());
    final difference = releaseDate?.difference(DateTime.now()).inDays ?? 0;
    final countdown = isUpcoming
        ? 'In ${difference < 1 ? 1 : difference} days'
        : releaseDate == null
        ? 'Not announced'
        : 'Released';
    final formattedDate = releaseDate == null
        ? 'Date not announced'
        : _formatLongDate(releaseDate);
    final reminderDate = _entry.reminderDate;

    return Column(
      children: [
        if (releaseDate != null) ...[
          _DetailCard(
            child: Row(
              children: [
                const _IconBadge(icon: Icons.calendar_month_outlined),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _eyebrow(_isMovie ? 'THEATRICAL DEBUT' : 'RELEASE DATE'),
                      const SizedBox(height: 3),
                      Text(
                        formattedDate,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                _OutlinedStatus(label: countdown),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        _DetailCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const _IconBadge(
                    icon: Icons.notifications_active_outlined,
                    showDot: true,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Release Date Reminder',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _OutlinedStatus(
                    label: _entry.reminderEnabled
                        ? 'ON'
                        : isUpcoming
                        ? 'UPCOMING'
                        : releaseDate == null
                        ? 'SET DATE'
                        : 'RELEASED',
                  ),
                  if (_notificationService.isPlatformSupported)
                    IconButton(
                      tooltip: 'Test Alert (5s)',
                      onPressed: _isSaving ? null : _scheduleTestAlert,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(
                        Icons.notifications_none_outlined,
                        color: AppColors.textMuted,
                        size: 18,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _entry.reminderEnabled
                          ? 'Reminder set for ${_formatReminderDateTime(reminderDate ?? DateTime.now())}'
                          : releaseDate == null
                          ? 'Choose a reminder date and time.'
                          : 'Scheduled for ${_formatLongDate(releaseDate)} · 9:00 AM',
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 11,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: widget.readOnly || _isSaving
                        ? null
                        : _toggleReminder,
                    icon: Icon(
                      _entry.reminderEnabled
                          ? Icons.check_circle_outline
                          : Icons.notifications_none_outlined,
                      size: 14,
                    ),
                    label: Text(
                      _entry.reminderEnabled ? 'Reminder Set' : 'Remind Me',
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _entry.reminderEnabled
                          ? AppColors.background
                          : AppColors.accent,
                      backgroundColor: _entry.reminderEnabled
                          ? AppColors.accent
                          : Colors.transparent,
                      side: BorderSide(
                        color: AppColors.accent.withValues(alpha: 0.75),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSynopsisCard() {
    final overview = _overview;
    final tmdbId = _entry.tmdbId;
    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _SectionHeading('Synopsis')),
              if (_entry.isManual && !widget.readOnly)
                IconButton(
                  tooltip: 'Edit synopsis',
                  onPressed: _editSynopsis,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.accent,
                    size: 17,
                  ),
                ),
              if (_tmdbRating != null)
                Text(
                  'TMDB ${_tmdbRating!.toStringAsFixed(1)}',
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            overview ?? 'No synopsis available.',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              height: 1.5,
            ),
          ),
          if (tmdbId != null && tmdbId.isNotEmpty) ...[
            const SizedBox(height: 12),
            _OutlinedStatus(label: 'TMDB ID: $tmdbId'),
          ],
        ],
      ),
    );
  }

  Future<void> _editSynopsis() async {
    final synopsis = await showDialog<String>(
      context: context,
      builder: (context) => _TextEntryDialog(
        title: 'Edit synopsis',
        initialText: _entry.synopsis ?? '',
        hint: 'Add a synopsis...',
        saveLabel: 'Save',
        minLines: 3,
        maxLines: 7,
      ),
    );
    if (synopsis == null || !mounted) return;
    final updated = _entryWithSynopsis(synopsis);
    await _saveLocalUpdate(updated, successMessage: 'Synopsis saved.');
  }

  WatchlistEntry _entryWithSynopsis(String synopsis) {
    return WatchlistEntry(
      entryId: _entry.entryId,
      catalogId: _entry.catalogId,
      tmdbId: _entry.tmdbId,
      title: _entry.title,
      mediaType: _entry.mediaType,
      status: _entry.status,
      posterUrl: _entry.posterUrl,
      posterBase64: _entry.posterBase64,
      synopsis: synopsis,
      releaseDate: _entry.releaseDate,
      isManual: _entry.isManual,
      backdropUrl: _entry.backdropUrl,
      runtimeMinutes: _entry.runtimeMinutes,
      director: _entry.director,
      tmdbRating: _entry.tmdbRating,
      rating: _entry.rating,
      reviewNotes: _entry.reviewNotes,
      isRewatch: _entry.isRewatch,
      containsSpoilers: _entry.containsSpoilers,
      watchedDate: _entry.watchedDate,
      isFavorite: _entry.isFavorite,
      screeningFormat: _entry.screeningFormat,
      venue: _entry.venue,
      createdAt: _entry.createdAt,
      tags: _entry.tags,
      reminderEnabled: _entry.reminderEnabled,
      reminderDate: _entry.reminderDate,
    );
  }

  Widget _buildProvidersCard() {
    final stream = _providers('flatrate');
    final rent = _providers('rent');
    final buy = _providers('buy');
    final free = _providers('free');
    final providersAvailable =
        stream.isNotEmpty ||
        rent.isNotEmpty ||
        buy.isNotEmpty ||
        free.isNotEmpty;
    final isInTheaters =
        _isMovie &&
        _releaseDate != null &&
        DateTime.now().difference(_releaseDate!).inDays >= 0 &&
        DateTime.now().difference(_releaseDate!).inDays <= 45;

    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.live_tv_outlined,
                color: AppColors.accent,
                size: 18,
              ),
              const SizedBox(width: 8),
              const Expanded(child: _SectionHeading('Where to Watch')),
              Text(
                _providerCountry,
                style: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isInTheaters) ...[
            _providerCategory('IN THEATERS', const []),
            const SizedBox(height: 9),
          ],
          if (stream.isNotEmpty) ...[
            _providerCategory('STREAM', stream),
            const SizedBox(height: 9),
          ],
          if (free.isNotEmpty) ...[
            _providerCategory('FREE', free),
            const SizedBox(height: 9),
          ],
          if (rent.isNotEmpty || buy.isNotEmpty) ...[
            _eyebrow('RENT OR BUY'),
            const SizedBox(height: 7),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final provider in rent)
                  _ProviderChip(provider: provider, mode: 'Rent'),
                for (final provider in buy)
                  _ProviderChip(provider: provider, mode: 'Buy'),
              ],
            ),
          ],
          if (!providersAvailable)
            const Text(
              'No streaming or rental listings available yet',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
        ],
      ),
    );
  }

  Widget _providerCategory(String label, List<Map<String, dynamic>> providers) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(label),
        const SizedBox(height: 7),
        if (providers.isEmpty)
          const _ProviderChip(label: 'Theatrical release')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final provider in providers)
                _ProviderChip(provider: provider),
            ],
          ),
      ],
    );
  }

  Widget _buildRatingAndNotesCard() {
    final useStars = _ratingMode == _RatingMode.stars;
    final selected = _entry.rating == null
        ? null
        : useStars
        ? (_entry.rating! / 2).round().clamp(1, 5)
        : _entry.rating!.round().clamp(1, 10);
    final options = useStars ? 5 : 10;

    return _DetailCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.star_rounded, color: AppColors.accent, size: 19),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _entry.rating == null
                      ? 'Your Rating'
                      : '${_entry.rating!.toStringAsFixed(1)} / 10',
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _RatingModeToggle(
                mode: _ratingMode,
                onChanged: (mode) => setState(() => _ratingMode = mode),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var value = 1; value <= options; value++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: value == options ? 0 : 5),
                    child: _RatingPill(
                      label: '$value',
                      selected: selected == value,
                      onTap: _isSaving
                          ? null
                          : () => _saveRating(
                              useStars ? value * 2.0 : value.toDouble(),
                            ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          InkWell(
            onTap: _saveNotes,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      _entry.reviewNotes?.trim().isNotEmpty == true
                          ? '“${_entry.reviewNotes}”'
                          : 'Add a personal note about this title...',
                      style: TextStyle(
                        color: _entry.reviewNotes?.trim().isNotEmpty == true
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                        fontSize: 12,
                        height: 1.45,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.edit_outlined,
                    color: AppColors.textMuted,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 13),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final tag in {..._tagSuggestions, ..._entry.tags}.toList())
                _TagChip(
                  label: tag,
                  selected: _entry.tags.contains(tag),
                  onTap: _isSaving ? null : () => _toggleTag(tag),
                ),
              ActionChip(
                avatar: const Icon(
                  Icons.add,
                  size: 14,
                  color: AppColors.accent,
                ),
                label: const Text('Add Tag'),
                onPressed: _isSaving ? null : _addTag,
                backgroundColor: AppColors.surface,
                side: BorderSide(
                  color: AppColors.accent.withValues(alpha: 0.28),
                ),
                labelStyle: const TextStyle(
                  color: AppColors.textMuted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  _RatingMode _ratingMode = _RatingMode.points;

  Widget _buildCreativesSection() {
    final people = _creatives;
    if (people.isEmpty) return const SizedBox.shrink();
    final director = _directorName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: _SectionHeading('Key Creatives')),
            if (director != null)
              Flexible(
                child: Text(
                  director.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 134,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: people.length,
            separatorBuilder: (context, index) => const SizedBox(width: 9),
            itemBuilder: (context, index) {
              final person = people[index];
              return _CreativeCard(
                person: person,
                role: index == 0 ? 'Top cast' : 'Cast',
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBottomAction() {
    final label = _isSaved
        ? 'In Watchlist • ${_entry.status}'
        : 'Add To WatchList';
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 850),
            child: SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                onPressed: _isSaving
                    ? null
                    : _isSaved
                    ? _showWatchlistActions
                    : _saveToWatchlist,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _isSaving
                    ? const SizedBox(
                        width: 19,
                        height: 19,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

enum _RatingMode { points, stars }

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceLow,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Colors.white.withValues(alpha: 0.055)),
      ),
      child: child,
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, this.showDot = false});

  final IconData icon;
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, color: AppColors.accent, size: 19),
        ),
        if (showDot)
          Positioned(
            top: -1,
            right: -1,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.surfaceLow, width: 1.5),
              ),
            ),
          ),
      ],
    );
  }
}

class _OutlinedStatus extends StatelessWidget {
  const _OutlinedStatus({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: AppColors.accent,
          fontSize: 9,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        color: AppColors.textPrimary,
        fontSize: 14,
        fontWeight: FontWeight.w800,
      ),
    );
  }
}

class _ProviderChip extends StatelessWidget {
  const _ProviderChip({this.provider, this.mode, this.label});

  final Map<String, dynamic>? provider;
  final String? mode;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final name = label ?? provider?['provider_name'] as String? ?? 'Provider';
    final logoPath = provider?['logo_path'];
    final logoUrl = _imageUrl(logoPath, 'w92');
    return Container(
      constraints: const BoxConstraints(minWidth: 72),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (logoUrl != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: Image.network(
                logoUrl,
                width: 20,
                height: 20,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) =>
                    const Icon(Icons.live_tv_outlined, size: 17),
              ),
            )
          else
            const Icon(
              Icons.live_tv_outlined,
              color: AppColors.accent,
              size: 17,
            ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (mode != null)
                Text(
                  mode!,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 8,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RatingModeToggle extends StatelessWidget {
  const _RatingModeToggle({required this.mode, required this.onChanged});

  final _RatingMode mode;
  final ValueChanged<_RatingMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _option('5★', _RatingMode.stars),
          _option('10 pt', _RatingMode.points),
        ],
      ),
    );
  }

  Widget _option(String label, _RatingMode value) {
    final selected = mode == value;
    return GestureDetector(
      onTap: () => onChanged(value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.white : AppColors.textMuted,
            fontSize: 9,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _RatingPill extends StatelessWidget {
  const _RatingPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.accent : AppColors.surface,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          alignment: Alignment.center,
          constraints: const BoxConstraints(minHeight: 28),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppColors.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      onPressed: onTap,
      avatar: selected
          ? const Icon(Icons.sell_outlined, size: 12, color: AppColors.accent)
          : null,
      label: Text(label),
      backgroundColor: AppColors.surface,
      side: BorderSide(
        color: selected
            ? AppColors.accent.withValues(alpha: 0.4)
            : Colors.white.withValues(alpha: 0.05),
      ),
      labelStyle: TextStyle(
        color: selected ? AppColors.accent : AppColors.textMuted,
        fontSize: 9,
        fontWeight: FontWeight.w600,
      ),
      visualDensity: VisualDensity.compact,
    );
  }
}

class _CreativeCard extends StatelessWidget {
  const _CreativeCard({required this.person, required this.role});

  final Map<String, dynamic> person;
  final String role;

  @override
  Widget build(BuildContext context) {
    final name = person['name'] as String? ?? 'Unknown';
    final profile = _imageUrl(person['profile_path'], 'w185');
    final character = person['character'];
    return SizedBox(
      width: 102,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.surfaceLow,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: Colors.white.withValues(alpha: 0.055)),
        ),
        child: Column(
          children: [
            ClipOval(
              child: SizedBox(
                width: 48,
                height: 48,
                child: profile == null
                    ? const PosterFallback(icon: Icons.person_outline)
                    : Image.network(
                        profile,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const PosterFallback(icon: Icons.person_outline),
                      ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              character is String && character.isNotEmpty ? character : role,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 8),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextEntryDialog extends StatefulWidget {
  const _TextEntryDialog({
    required this.title,
    required this.hint,
    required this.saveLabel,
    this.initialText = '',
    this.maxLength,
    this.minLines = 1,
    this.maxLines = 1,
    this.textCapitalization = TextCapitalization.sentences,
  });

  final String title;
  final String hint;
  final String saveLabel;
  final String initialText;
  final int? maxLength;
  final int minLines;
  final int maxLines;
  final TextCapitalization textCapitalization;

  @override
  State<_TextEntryDialog> createState() => _TextEntryDialogState();
}

class _TextEntryDialogState extends State<_TextEntryDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surfaceLow,
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        maxLength: widget.maxLength,
        keyboardType: widget.maxLines > 1
            ? TextInputType.multiline
            : TextInputType.text,
        textCapitalization: widget.textCapitalization,
        style: const TextStyle(color: AppColors.textPrimary),
        decoration: InputDecoration(
          hintText: widget.hint,
          filled: widget.maxLines > 1,
          fillColor: AppColors.surface,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.saveLabel)),
      ],
    );
  }
}

class _DetailsLoadError extends StatelessWidget {
  const _DetailsLoadError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.cloud_off_outlined,
            color: AppColors.accent,
            size: 18,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'Could not load TMDB details. Showing saved information. $error',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

Widget _eyebrow(String text) {
  return Text(
    text,
    style: const TextStyle(
      color: AppColors.textMuted,
      fontSize: 8,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.6,
    ),
  );
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

List<Object?> _asList(Object? value) => value is List ? value : const [];

DateTime? _dateFromDetails(Map<String, dynamic> details) {
  final releaseDates = _asMap(details['release_dates']);
  final results = _asList(releaseDates?['results'])
      .map(_asMap)
      .whereType<Map<String, dynamic>>()
      .toList();
  for (final country in [
    ...results.where((record) => record['iso_3166_1'] == 'PH'),
    ...results.where((record) => record['iso_3166_1'] == 'US'),
    ...results.where(
      (record) => record['iso_3166_1'] != 'PH' && record['iso_3166_1'] != 'US',
    ),
  ]) {
    final dates = _asList(country['release_dates'])
        .map(_asMap)
        .whereType<Map<String, dynamic>>()
        .toList();
    final theatricalDates = dates.where((record) => record['type'] == 3);
    for (final record in theatricalDates) {
      final date = record['release_date'];
      if (date is String) {
        final parsed = DateTime.tryParse(date);
        if (parsed != null) return parsed;
      }
    }
  }
  final date = details['release_date'] ?? details['first_air_date'];
  return date is String ? DateTime.tryParse(date) : null;
}

int? _movieRuntime(Map<String, dynamic> details) {
  final value = details['runtime'];
  return value is num ? value.toInt() : null;
}

int? _tvRuntime(Map<String, dynamic> details) {
  final values = _asList(details['episode_run_time']);
  return values.isNotEmpty && values.first is num
      ? (values.first as num).toInt()
      : null;
}

String? _formatRuntime(int? minutes) {
  if (minutes == null || minutes <= 0) return null;
  final hours = minutes ~/ 60;
  final remainingMinutes = minutes % 60;
  if (hours == 0) return '${minutes}m';
  return '${hours}h ${remainingMinutes}m';
}

String _formatLongDate(DateTime date) {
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
  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

String _formatReminderDateTime(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour >= 12 ? 'PM' : 'AM';
  return '${_formatLongDate(date)} · $hour:$minute $period';
}

String? _imageUrl(Object? path, String size) {
  if (path is! String || path.isEmpty) return null;
  return 'https://image.tmdb.org/t/p/$size$path';
}
