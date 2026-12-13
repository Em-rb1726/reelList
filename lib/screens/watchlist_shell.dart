import 'package:material_ui/material_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/watchlist_entry.dart';
import '../services/firestore_service.dart';
import '../services/tmdb_service.dart';
import '../theme/app_colors.dart';
import 'history_screen.dart';
import 'home_tab.dart';
import 'watchlist_screen.dart';
import 'add_entry.dart';
import 'edit_entry.dart';
import 'search_tab.dart';
import 'title_details.dart';
import 'log_entry_screen.dart';

class WatchlistShell extends StatefulWidget {
  const WatchlistShell({
    super.key,
    this.watchlistStore,
    this.tmdbService,
    this.profilePhotoBase64,
  });

  final WatchlistStore? watchlistStore;
  final TmdbService? tmdbService;
  final String? profilePhotoBase64;

  @override
  State<WatchlistShell> createState() => _WatchlistShellState();
}

class _WatchlistShellState extends State<WatchlistShell> {
  late final WatchlistStore _watchlistStore;
  late Stream<List<WatchlistEntry>> _watchlistStream;
  late Stream<List<WatchlistEntry>> _historyStream;
  int _tabIndex = 0;
  String _homeFilter = 'All Titles';

  @override
  void initState() {
    super.initState();
    _watchlistStore = widget.watchlistStore ?? FirestoreService();
    _watchlistStream = _watchlistStore.watchlistEntries();
    _historyStream = _watchlistStore.watchHistory();
  }

  Future<void> _addTitle({String? initialTitle}) async {
    final title = await showModalBottomSheet<WatchlistEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLow,
      builder: (context) => AddEntrySheet(initialTitle: initialTitle),
    );
    if (title == null || !mounted) return;

    try {
      final existingEntries = await _watchlistStore.watchlistEntries().first;
      if (!mounted) return;
      final normalizedTitle = title.title.trim().toLowerCase();
      final duplicate = existingEntries.any(
        (entry) =>
            entry.title.trim().toLowerCase() == normalizedTitle &&
            entry.mediaType.toLowerCase() == title.mediaType.toLowerCase(),
      );
      if (duplicate) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('This title is already in your watchlist.'),
            ),
          );
        return;
      }

      await _watchlistStore.saveEntry(title);
      if (!mounted) return;
      setState(() {
        _tabIndex = 0;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Added ${title.title} to your watchlist.')),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not save ${title.title}: $error')),
        );
    }
  }

  Future<void> _openDetails(WatchlistEntry title) async {
    final outcome = await showModalBottomSheet<EditEntryOutcome>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      builder: (context) => TitleDetailsSheet(
        title: title,
        watchlistStore: _watchlistStore,
        tmdbService: widget.tmdbService,
      ),
    );
    if (outcome == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            outcome.wasDeleted
                ? 'Removed ${outcome.title} from your watchlist.'
                : 'Updated ${outcome.title}.',
          ),
        ),
      );
  }

  Future<void> _openHistoryDetails(WatchlistEntry entry) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surfaceLow,
      builder: (context) => TitleDetailsSheet(
        title: entry,
        tmdbService: widget.tmdbService,
        readOnly: true,
      ),
    );
  }

  Future<void> _deleteHistoryEntry(WatchlistEntry entry) async {
    try {
      await _watchlistStore.deleteWatchHistory(entry.entryId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Removed ${entry.title} from history.')),
        );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('Could not remove ${entry.title}: $error')),
        );
    }
  }

  Future<void> _openLogger() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => LogEntryScreen(watchlistStore: _watchlistStore),
      ),
    );
  }

  Future<void> _confirmSignOut() async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceLow,
        title: const Text('Sign out?'),
        content: const Text('You can sign back in to access your watchlist.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (shouldSignOut != true) return;

    try {
      await FirebaseAuth.instance.signOut();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Could not sign out: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<WatchlistEntry>>(
      stream: _watchlistStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Could not load your watchlist.',
                      style: TextStyle(color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${snapshot.error}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textMuted),
                    ),
                    TextButton(
                      onPressed: () => setState(
                        () => _watchlistStream = _watchlistStore
                            .watchlistEntries(),
                      ),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppColors.accent),
            ),
          );
        }

        final watchlist = snapshot.data!;
        final pages = [
          HomeTab(
            titles: watchlist,
            allTitles: watchlist,
            filter: _homeFilter,
            onFilterChanged: (filter) => setState(() => _homeFilter = filter),
            onOpenDetails: _openDetails,
            onAdd: () => _addTitle(),
            tmdbService: widget.tmdbService,
            firestoreService: _watchlistStore,
            onSignOut: _confirmSignOut,
            profilePhotoBase64: widget.profilePhotoBase64,
          ),
          SearchTab(
            onOpenDetails: _openDetails,
            onAdd: (query) => _addTitle(initialTitle: query),
            tmdbService: widget.tmdbService,
            firestoreService: _watchlistStore,
          ),
          WatchlistScreen(
            entries: watchlist,
            watchlistStore: _watchlistStore,
            onOpenDetails: _openDetails,
            onAdd: () => _addTitle(),
          ),
          HistoryScreen(
            entries: _historyStream,
            onOpenDetails: _openHistoryDetails,
            onDeleteHistory: _deleteHistoryEntry,
            onOpenLogger: _openLogger,
          ),
        ];

        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: IndexedStack(index: _tabIndex, children: pages),
          ),
          bottomNavigationBar: NavigationBar(
            height: 72,
            backgroundColor: AppColors.surface,
            indicatorColor: AppColors.accent.withValues(alpha: 0.16),
            selectedIndex: _tabIndex,
            onDestinationSelected: (index) => setState(() => _tabIndex = index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore, color: AppColors.accent),
                label: 'Explore',
              ),
              NavigationDestination(
                icon: Icon(Icons.search),
                selectedIcon: Icon(Icons.search, color: AppColors.accent),
                label: 'Search',
              ),
              NavigationDestination(
                icon: Icon(Icons.bookmark_border),
                selectedIcon: Icon(Icons.bookmark, color: AppColors.accent),
                label: 'Watchlist',
              ),
              NavigationDestination(
                icon: Icon(Icons.history),
                selectedIcon: Icon(Icons.history, color: AppColors.accent),
                label: 'History',
              ),
            ],
          ),
        );
      },
    );
  }
}
