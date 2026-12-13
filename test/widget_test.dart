import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_project/models/watchlist_entry.dart';
import 'package:flutter_project/screens/edit_entry.dart';
import 'package:flutter_project/screens/title_details.dart';
import 'package:flutter_project/screens/watchlist_shell.dart';
import 'package:flutter_project/services/firestore_service.dart';
import 'package:flutter_project/services/tmdb_service.dart';

void main() {
  testWidgets('loads rich TMDB movie details in the title sheet', (
    tester,
  ) async {
    final tmdb = _FakeTmdbService();
    final detailsCompleter = Completer<Map<String, dynamic>>();
    tmdb.movieDetailsCompleter = detailsCompleter;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(title: _savedHobbit(), tmdbService: tmdb),
        ),
      ),
    );
    await tester.pump();

    expect(tmdb.movieDetailIds, [123]);
    expect(find.text('Loading TMDB details...'), findsOneWidget);

    detailsCompleter.complete(_movieDetails());
    await tester.pumpAndSettle();

    expect(find.text('Title Details'), findsOneWidget);
    expect(find.text('The Story of the Hobbit'), findsOneWidget);
    expect(find.text('An Unexpected Journey'), findsOneWidget);
    expect(find.text('8.9'), findsOneWidget);
    expect(find.text('July 21, 2023'), findsOneWidget);
    expect(find.text('2h 1m'), findsOneWidget);
    expect(find.text('Released'), findsOneWidget);
    expect(find.text('Adventure'), findsOneWidget);
    expect(find.text('Fantasy'), findsOneWidget);
    expect(find.text('PG-13'), findsOneWidget);
    expect(find.text('Where to Watch'), findsOneWidget);
    expect(find.text('Max'), findsOneWidget);
    expect(find.text('Key Creatives'), findsOneWidget);
    expect(find.textContaining('PETER JACKSON'), findsOneWidget);
    expect(find.text('Edit Entry'), findsOneWidget);
    expect(find.text('Release Date Reminder'), findsOneWidget);
    expect(find.text('My Rating & Personal Notes'), findsNothing);
    tmdb.close();
  });

  testWidgets('loads TV series metadata and handles manual entries locally', (
    tester,
  ) async {
    final tmdb = _FakeTmdbService();
    const series = WatchlistEntry(
      entryId: 'tmdb-series-456',
      catalogId: null,
      tmdbId: '456',
      title: 'The Expanse',
      mediaType: 'Series',
      status: 'Want to Watch',
      posterUrl: null,
      synopsis: 'Saved series synopsis.',
      releaseDate: null,
      isManual: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(title: series, tmdbService: tmdb),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tmdb.tvDetailIds, [456]);
    expect(find.text('2 seasons · 10 episodes'), findsOneWidget);
    expect(find.text('Returning Series'), findsOneWidget);
    expect(find.text('Drama'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    final manual = WatchlistEntry(
      entryId: 'manual-1',
      catalogId: null,
      tmdbId: null,
      title: 'My Local Film',
      mediaType: 'Movie',
      status: 'Owned',
      posterUrl: null,
      synopsis: 'A locally saved synopsis.',
      releaseDate: DateTime(2020, 3, 5),
      isManual: true,
      runtimeMinutes: 90,
      tmdbRating: 6.5,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(title: manual, tmdbService: tmdb),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A locally saved synopsis.'), findsOneWidget);
    expect(find.text('6.5'), findsOneWidget);
    expect(find.text('March 5, 2020'), findsOneWidget);
    expect(find.text('1h 30m'), findsOneWidget);
    expect(tmdb.movieDetailIds, isEmpty);
    tmdb.close();
  });

  testWidgets('shows saved metadata when TMDB details fail', (tester) async {
    final tmdb = _FakeTmdbService()
      ..movieDetailsError = StateError('TMDB unavailable');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(title: _savedHobbit(), tmdbService: tmdb),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A hobbit goes on an adventure.'), findsOneWidget);
    expect(find.textContaining('Could not load TMDB details.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    tmdb.close();
  });

  testWidgets('saves rating, notes, tags, and reminder on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final entry = _manualEntry(
      status: 'Want to Watch',
      releaseDate: DateTime.now().add(const Duration(days: 30)),
    );
    final store = _FakeWatchlistStore()..entries.add(entry);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(title: entry, watchlistStore: store),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Your Rating'));
    await tester.tap(find.text('8').last);
    await tester.pumpAndSettle();
    expect(store.entries.last.rating, 8);

    await tester.ensureVisible(
      find.text('Add a personal note about this title...'),
    );
    await tester.tap(find.text('Add a personal note about this title...'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'A future favorite.');
    await tester.tap(find.text('Save Notes'));
    await tester.pumpAndSettle();
    expect(store.entries.last.reviewNotes, 'A future favorite.');

    await tester.ensureVisible(find.text('Must Watch in IMAX'));
    await tester.tap(find.text('Must Watch in IMAX'));
    await tester.pumpAndSettle();
    expect(store.entries.last.tags, contains('Must Watch in IMAX'));

    await tester.ensureVisible(find.text('Remind Me'));
    await tester.tap(find.text('Remind Me'));
    await tester.pumpAndSettle();
    expect(find.text('Choose reminder date'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(store.entries.last.reminderEnabled, isFalse);
    expect(store.entries.last.reminderDate, isNull);

    await tester.tap(find.text('Remind Me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(find.text('Choose reminder time'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await tester.pumpAndSettle();
    expect(store.entries.last.reminderEnabled, isFalse);
    expect(store.entries.last.reminderDate, isNull);

    await tester.tap(find.text('Remind Me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK').last);
    await tester.pumpAndSettle();
    expect(store.entries.last.reminderEnabled, isTrue);
    final reminderDate = store.entries.last.reminderDate!;
    expect(reminderDate.year, entry.releaseDate!.year);
    expect(reminderDate.month, entry.releaseDate!.month);
    expect(reminderDate.day, entry.releaseDate!.day);
    expect(reminderDate.hour, 9);
    expect(reminderDate.minute, 0);
    expect(find.textContaining('Reminder set for '), findsOneWidget);
    expect(find.textContaining('9:00 AM'), findsOneWidget);
    await tester.ensureVisible(find.text('Reminder Set'));
    await tester.tap(find.text('Reminder Set'));
    await tester.pumpAndSettle();
    expect(store.entries.last.reminderEnabled, isFalse);
    expect(store.entries.last.reminderDate, isNull);
    tester.view.physicalSize = const Size(1280, 720);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await store.close();
  });

  testWidgets('editing a manual entry updates it and logs completion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _FakeWatchlistStore()
      ..entries.add(_manualEntry(status: 'Want-to-Watch'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(
            title: _manualEntry(status: 'Want-to-Watch'),
            watchlistStore: store,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Edit Entry'));
    await tester.pumpAndSettle();

    expect(find.text('Edit Entry'), findsWidgets);
    expect(find.text('Watch Status'), findsOneWidget);
    expect(find.text('Upload Poster Image'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Renamed Film');
    await tester.enterText(find.byType(TextField).at(1), '2024');
    await tester.tap(find.text('Series'));
    await tester.tap(find.text('Completed'));
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(store.entries.single.title, 'Renamed Film');
    expect(store.entries.single.releaseDate?.year, 2024);
    expect(store.entries.single.mediaType, 'Series');
    expect(store.entries.single.status, 'Completed');
    expect(store.completionLogs, hasLength(1));
    expect(store.completionLogs.single['title'], 'Renamed Film');
    expect(store.completionLogs.single['media_type'], 'Series');
    expect(store.completionLogs.single['tmdb_id'], isNull);
    expect(
      store.completionLogs.single['poster_path'],
      'https://example.com/poster.jpg',
    );
    expect(store.completionLogs.single['completed_at'], isA<DateTime>());
    await store.close();
  });

  testWidgets(
    'editing an already completed entry does not log completion twice',
    (tester) async {
      final store = _FakeWatchlistStore()
        ..entries.add(_manualEntry(status: 'Completed'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TitleDetailsSheet(
              title: _manualEntry(status: 'Completed'),
              watchlistStore: store,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit Entry'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(store.entries.single.status, 'Completed');
      expect(store.completionLogs, isEmpty);
      await store.close();
    },
  );

  testWidgets('saving from Title Details closes cleanly and refreshes Home', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final entry = _manualEntry(status: 'Watching');
    final store = _FakeWatchlistStore()..entries.add(entry);
    await _pumpApp(tester, store);
    await tester.scrollUntilVisible(
      find.text('Local Film'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Local Film').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Edit Entry'));
    await tester.tap(find.text('Edit Entry'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'Title',
      ),
      'Changed Film',
    );
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(store.entries.single.title, 'Changed Film');
    expect(find.text('Changed Film'), findsOneWidget);
    expect(find.text('Updated Changed Film.'), findsOneWidget);
    await store.close();
  });

  testWidgets('removing an entry requires confirmation and deletes it', (
    tester,
  ) async {
    final entry = _manualEntry(status: 'Watching');
    final store = _FakeWatchlistStore()..entries.add(entry);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TitleDetailsSheet(title: entry, watchlistStore: store),
        ),
      ),
    );
    await tester.tap(find.text('Edit Entry'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Remove from Watchlist'));
    await tester.tap(find.text('Remove from Watchlist'));
    await tester.pumpAndSettle();

    expect(find.text('Remove from Watchlist?'), findsOneWidget);
    expect(store.entries, hasLength(1));
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(store.entries, isEmpty);
    expect(store.deletedEntryIds, ['manual-1']);
    await store.close();
  });

  testWidgets('shows an empty live watchlist and opens search', (tester) async {
    final store = _FakeWatchlistStore();
    await _pumpApp(tester, store);

    expect(find.byTooltip('Profile'), findsOneWidget);
    expect(find.byTooltip('Add title'), findsNothing);
    expect(find.text('EXPLORE / TRENDING'), findsOneWidget);
    expect(find.byTooltip('Release alerts'), findsNothing);
    expect(find.text('0 selections'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Your watchlist is empty.'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Your watchlist is empty.'), findsOneWidget);
    expect(find.text('Severance: S2'), findsNothing);
    expect(find.text('Dune: Part Two'), findsNothing);

    await tester.tap(find.text('Watchlist'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('watchlist-new-entry')), findsOneWidget);
    await tester.tap(find.text('Explore'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    final searchField = tester.widget<TextField>(find.byType(TextField));
    expect(searchField.decoration?.hintText, 'Search movies & series...');
    expect(find.text('LIVE TMDB LOOKUP ENABLED'), findsOneWidget);
    expect(find.text('Search the TMDB catalog'), findsOneWidget);
    await store.close();
  });

  testWidgets('Home See All opens paginated, filterable TMDB Explore', (
    tester,
  ) async {
    final store = _FakeWatchlistStore();
    final tmdb = _FakeTmdbService()
      ..movieDiscoverResponses[1] = _discoveryResponse(
        mediaType: 'movie',
        count: 12,
      )
      ..tvDiscoverResponses[1] = _discoveryResponse(mediaType: 'tv', count: 4);
    await _pumpApp(tester, store, tmdb);

    await tester.tap(find.text('See All'));
    await tester.pumpAndSettle();

    expect(find.text('• Explore'), findsOneWidget);
    expect(find.text('All (16)'), findsOneWidget);
    expect(find.text('Movie 1'), findsOneWidget);
    expect(find.text('Series 1'), findsOneWidget);
    expect(find.text('★ 8.6'), findsWidgets);

    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('Movies (12)'), findsOneWidget);
    expect(find.text('Movie 1'), findsOneWidget);

    await tester.tap(find.text('Series'));
    await tester.pumpAndSettle();
    expect(find.text('Series (4)'), findsOneWidget);
    expect(find.text('Series 1'), findsOneWidget);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add to watchlist').first);
    await tester.pumpAndSettle();
    expect(store.entries, hasLength(1));
    expect(store.entries.single.title, 'Movie 1');
    expect(find.byTooltip('Already saved'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Next ›'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Next ›'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next ›'));
    await tester.pumpAndSettle();
    expect(find.text('Showing 10–16 of 16 titles'), findsOneWidget);
    expect(find.text('Page 2 of 2'), findsOneWidget);
    await store.close();
  });

  testWidgets('Home searches TMDB and saves a result to Firestore', (
    tester,
  ) async {
    final store = _FakeWatchlistStore();
    final tmdb = _FakeTmdbService();
    await _pumpApp(tester, store, tmdb);

    await tester.enterText(find.byType(TextField).first, 'the hobbit');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();

    expect(tmdb.searchQueries, ['the hobbit']);
    expect(find.text('The Hobbit'), findsOneWidget);

    await tester.tap(find.byTooltip('Add to watchlist').first);
    await tester.pump();
    await tester.pump();

    expect(store.entries, hasLength(1));
    expect(store.entries.single.title, 'The Hobbit');
    expect(store.entries.single.tmdbId, '123');
    expect(
      store.entries.single.posterUrl,
      'https://image.tmdb.org/t/p/w500/poster.jpg',
    );
    expect(store.entries.single.synopsis, 'A hobbit goes on an adventure.');
    await tester.scrollUntilVisible(
      find.text('1 selections'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('1 selections'), findsOneWidget);
    await store.close();
  });

  testWidgets('Search detects titles already saved in Firestore', (
    tester,
  ) async {
    final store = _FakeWatchlistStore()..entries.add(_savedHobbit());
    final tmdb = _FakeTmdbService();
    await _pumpApp(tester, store, tmdb);

    await tester.tap(find.text('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'the hobbit');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.pump();

    expect(tmdb.searchQueries, ['the hobbit']);
    expect(find.text('Already in watchlist · Owned'), findsOneWidget);
    expect(find.text('3 matches'), findsOneWidget);
    expect(find.text('MOVIE'), findsNWidgets(2));
    expect(find.text('SERIES'), findsOneWidget);
    expect(find.text('· Dec 14, 2012'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text("Can't find it? Add manually"),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text(
        'Adds a custom title with is_manual: true to your personal watchlist.',
      ),
      findsOneWidget,
    );
    expect(store.entries, hasLength(1));
    await store.close();
  });

  testWidgets('Search bookmarks a TMDB result in Firestore', (tester) async {
    final store = _FakeWatchlistStore();
    final tmdb = _FakeTmdbService();
    await _pumpApp(tester, store, tmdb);

    await tester.tap(find.text('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'the hobbit');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.pump();

    expect(tmdb.searchQueries, ['the hobbit']);
    expect(find.text('Quick tap'), findsOneWidget);
    await tester.tap(find.text('Want'));
    await tester.pump();
    await tester.pump();

    expect(store.entries, hasLength(1));
    expect(store.entries.single.title, 'The Hobbit');
    expect(find.text('Already in watchlist · Want to Watch'), findsOneWidget);
    await store.close();
  });

  testWidgets('adds a custom title to the live watchlist', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = _FakeWatchlistStore();
    await _pumpApp(tester, store);

    await _openWatchlistAdd(tester);
    expect(find.text('Add Custom Entry'), findsOneWidget);
    expect(find.text('Upload Poster Image'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Movie or series name'),
      'Arrival',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.hintText == 'e.g. 2025',
      ),
      '2025',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.hintText == 'https://example.com/poster.jpg',
      ),
      'https://example.com/arrival.jpg',
    );
    await tester.ensureVisible(find.text('Watching'));
    await tester.tap(find.text('Watching'));
    tester.binding.focusManager.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save Entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Entry'));
    await tester.pumpAndSettle();

    expect(find.text('Title is required.'), findsNothing);
    expect(
      find.text('Enter a valid year between 1888 and 9999.'),
      findsNothing,
    );
    expect(find.text('Enter a valid http or https poster URL.'), findsNothing);
    expect(find.text('Add Custom Entry'), findsNothing);
    expect(store.entries, hasLength(1));
    await tester.scrollUntilVisible(
      find.text('Arrival'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Arrival'), findsOneWidget);
    expect(find.text('1 selections'), findsOneWidget);
    expect(store.entries.single.title, 'Arrival');
    expect(store.entries.single.mediaType, 'Movie');
    expect(store.entries.single.status, 'Watching');
    expect(store.entries.single.releaseDate?.year, 2025);
    expect(store.entries.single.posterUrl, 'https://example.com/arrival.jpg');
    expect(store.entries.single.isManual, isTrue);
    expect(find.text('Added Arrival to your watchlist.'), findsOneWidget);
    await store.close();
  });

  testWidgets('Search manual-entry CTA opens prefilled custom entry form', (
    tester,
  ) async {
    final store = _FakeWatchlistStore();
    final tmdb = _FakeTmdbService();
    await _pumpApp(tester, store, tmdb);

    await tester.tap(find.text('Search'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'The Hobbit');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text('Create Custom Entry'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Create Custom Entry'));
    await tester.pumpAndSettle();

    expect(find.text('Add Custom Entry'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'Movie or series name'),
          )
          .controller!
          .text,
      'The Hobbit',
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Can't find it? Add manually"));
    await tester.pumpAndSettle();
    expect(find.text('Add Custom Entry'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(
            find.widgetWithText(TextField, 'Movie or series name'),
          )
          .controller!
          .text,
      'The Hobbit',
    );
    await store.close();
  });

  testWidgets('custom entry form displays validation errors', (tester) async {
    final store = _FakeWatchlistStore();
    await _pumpApp(tester, store);

    await _openWatchlistAdd(tester);
    await tester.ensureVisible(find.text('Save Entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Entry'));
    await tester.pump();

    await tester.ensureVisible(find.text('Title is required.'));
    expect(find.text('Title is required.'), findsOneWidget);
    expect(find.text('Add Custom Entry'), findsOneWidget);
    expect(store.entries, isEmpty);
    await store.close();
  });

  testWidgets('custom entry duplicate is not saved', (tester) async {
    final store = _FakeWatchlistStore()
      ..entries.add(
        const WatchlistEntry(
          entryId: 'manual-existing',
          catalogId: null,
          tmdbId: null,
          title: 'Arrival',
          mediaType: 'Movie',
          status: 'Completed',
          posterUrl: null,
          synopsis: null,
          releaseDate: null,
          isManual: true,
        ),
      );
    await _pumpApp(tester, store);

    await _openWatchlistAdd(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Movie or series name'),
      ' arrival ',
    );
    await tester.ensureVisible(find.text('Save Entry'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Entry'));
    await tester.pumpAndSettle();

    expect(store.entries, hasLength(1));
    expect(
      find.text('This title is already in your watchlist.'),
      findsOneWidget,
    );
    await store.close();
  });

  testWidgets('history logger writes and removes a live history entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _FakeWatchlistStore();
    await _pumpApp(tester, store);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Open Logger'));
    await tester.tap(find.text('Open Logger'));
    await tester.pumpAndSettle();

    expect(find.text('Log Entry - Rating'), findsOneWidget);
    await tester.tap(find.text('Save as Draft'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Draft stays on this screen and will not appear in History until saved.',
      ),
      findsOneWidget,
    );
    expect(store.history, isEmpty);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Can't find it? Add a custom title"));
    await tester.pumpAndSettle();
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      'A Test Film',
    );
    await tester.tap(find.text('Use Title'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save to Watch History'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save to Watch History'));
    await tester.pumpAndSettle();

    expect(store.history.single.title, 'A Test Film');
    final historyEntryId = store.history.single.entryId;
    expect(find.text('A Test Film'), findsOneWidget);
    await tester.tap(find.text('A Test Film'));
    await tester.pumpAndSettle();
    expect(find.text('Title Details'), findsOneWidget);
    expect(find.text('Edit Entry'), findsNothing);
    await tester.tap(find.byTooltip('Close title details'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('History entry actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from history'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(store.deletedHistoryIds, [historyEntryId]);
    expect(store.history, isEmpty);
    await store.close();
  });

  testWidgets('logging a watchlist title completes the existing entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final title = _manualEntry(status: 'Watching');
    final store = _FakeWatchlistStore()..entries.add(title);
    await _pumpApp(tester, store);
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Open Logger'));
    await tester.tap(find.text('Open Logger'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Local Film'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Re-watch'));
    await tester.tap(find.text('Favorite').first);
    await tester.tap(find.text('9.5'));
    await tester.tap(find.text('Save to Watch History'));
    await tester.pumpAndSettle();

    expect(store.history.single.title, 'Local Film');
    expect(store.history.single.rating, 9.5);
    expect(store.history.single.isRewatch, isTrue);
    expect(store.history.single.isFavorite, isTrue);
    expect(store.entries.single.status, 'Completed');
    expect(store.entries.single.rating, 9.5);
    await store.close();
  });

  testWidgets('editing an unsaved TMDB title creates a watchlist entry', (
    tester,
  ) async {
    final title = WatchlistEntry(
      entryId: 'tmdb-series-5920',
      catalogId: null,
      tmdbId: '5920',
      title: 'The Example Series',
      mediaType: 'Series',
      status: 'Want-to-Watch',
      posterUrl: 'https://example.com/poster.jpg',
      synopsis: 'A series synopsis.',
      releaseDate: DateTime(2024, 1, 1),
      isManual: false,
    );
    final store = _FakeWatchlistStore();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditEntrySheet(entry: title, watchlistStore: store),
        ),
      ),
    );

    await tester.tap(find.text('Completed'));
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(store.entries, hasLength(1));
    final saved = store.entries.single;
    expect(saved.entryId, 'tmdb-series-5920');
    expect(saved.tmdbId, '5920');
    expect(saved.title, 'The Example Series');
    expect(saved.posterUrl, 'https://example.com/poster.jpg');
    expect(saved.releaseDate, DateTime(2024, 1, 1));
    expect(saved.mediaType, 'Series');
    expect(saved.isManual, isFalse);
    expect(saved.status, 'Completed');
    expect(store.completionLogs, hasLength(1));
    await store.close();
  });

  testWidgets('removing an unsaved title from watchlist closes cleanly', (
    tester,
  ) async {
    final title = _savedHobbit();
    final store = _FakeWatchlistStore();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EditEntrySheet(entry: title, watchlistStore: store),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Remove from Watchlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from Watchlist'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(store.entries, isEmpty);
    expect(store.deletedEntryIds, [title.entryId]);
    expect(find.textContaining('Could not save changes'), findsNothing);
    await store.close();
  });
}

Widget _app(_FakeWatchlistStore store, [_FakeTmdbService? tmdb]) {
  return MaterialApp(
    home: WatchlistShell(watchlistStore: store, tmdbService: tmdb),
  );
}

Future<void> _pumpApp(
  WidgetTester tester,
  _FakeWatchlistStore store, [
  _FakeTmdbService? tmdb,
]) async {
  await tester.pumpWidget(_app(store, tmdb));
  await tester.pump();
  await tester.pump();
}

Future<void> _openWatchlistAdd(WidgetTester tester) async {
  await tester.tap(find.text('Watchlist'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('watchlist-new-entry')));
  await tester.pumpAndSettle();
}

WatchlistEntry _savedHobbit() => const WatchlistEntry(
  entryId: 'tmdb-movie-123',
  catalogId: null,
  tmdbId: '123',
  title: 'The Hobbit',
  mediaType: 'Movie',
  status: 'Owned',
  posterUrl: 'https://image.tmdb.org/t/p/w500/poster.jpg',
  synopsis: 'A hobbit goes on an adventure.',
  releaseDate: null,
  isManual: false,
);

WatchlistEntry _manualEntry({required String status, DateTime? releaseDate}) =>
    WatchlistEntry(
      entryId: 'manual-1',
      catalogId: null,
      tmdbId: null,
      title: 'Local Film',
      mediaType: 'Movie',
      status: status,
      posterUrl: 'https://example.com/poster.jpg',
      synopsis: null,
      releaseDate: releaseDate ?? DateTime(2020),
      isManual: true,
    );

class _FakeWatchlistStore implements WatchlistStore {
  final entries = <WatchlistEntry>[];
  final history = <WatchlistEntry>[];
  final completionLogs = <Map<String, Object?>>[];
  final deletedEntryIds = <String>[];
  final deletedHistoryIds = <String>[];
  final _updates = StreamController<List<WatchlistEntry>>.broadcast();
  final _historyUpdates = StreamController<List<WatchlistEntry>>.broadcast();

  @override
  Stream<List<WatchlistEntry>> watchlistEntries() async* {
    yield List.unmodifiable(entries);
    yield* _updates.stream;
  }

  @override
  Stream<List<WatchlistEntry>> watchHistory() async* {
    yield List.unmodifiable(history);
    yield* _historyUpdates.stream;
  }

  @override
  Future<List<WatchlistEntry>> findEntriesByTmdbIds(
    Iterable<String> tmdbIds,
  ) async {
    final ids = tmdbIds.toSet();
    return entries.where((entry) => ids.contains(entry.tmdbId)).toList();
  }

  @override
  Future<void> saveEntry(WatchlistEntry entry) async {
    entries.add(entry);
    _updates.add(List.unmodifiable(entries));
  }

  @override
  Future<void> updateEntry(
    WatchlistEntry entry, {
    DateTime? completedAt,
  }) async {
    final index = entries.indexWhere((item) => item.entryId == entry.entryId);
    if (index < 0) {
      entries.add(entry);
    } else {
      entries[index] = entry;
    }
    if (completedAt != null) {
      completionLogs.add({
        'title': entry.title,
        'media_type': entry.mediaType,
        'tmdb_id': entry.tmdbId,
        'poster_path': entry.posterUrl,
        'completed_at': completedAt,
      });
    }
    _updates.add(List.unmodifiable(entries));
  }

  @override
  Future<void> deleteEntry(String entryId) async {
    deletedEntryIds.add(entryId);
    entries.removeWhere((entry) => entry.entryId == entryId);
    _updates.add(List.unmodifiable(entries));
  }

  @override
  Future<WatchlistEntry> addWatchHistory(WatchlistEntry entry) async {
    history.add(entry);
    _historyUpdates.add(List.unmodifiable(history));
    return entry;
  }

  @override
  Future<WatchlistEntry> logWatchHistory(
    WatchlistEntry entry, {
    required bool updateWatchlistEntry,
  }) async {
    if (updateWatchlistEntry) {
      final index = entries.indexWhere((item) => item.entryId == entry.entryId);
      if (index < 0) throw StateError('Entry not found: ${entry.entryId}');
      entries[index] = WatchlistEntry(
        entryId: entry.entryId,
        catalogId: entry.catalogId,
        tmdbId: entry.tmdbId,
        title: entry.title,
        mediaType: entry.mediaType,
        status: 'Completed',
        posterUrl: entry.posterUrl,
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
      );
      _updates.add(List.unmodifiable(entries));
    }
    return addWatchHistory(entry);
  }

  @override
  Future<void> deleteWatchHistory(String entryId) async {
    deletedHistoryIds.add(entryId);
    history.removeWhere((entry) => entry.entryId == entryId);
    _historyUpdates.add(List.unmodifiable(history));
  }

  Future<void> close() async {
    await _updates.close();
    await _historyUpdates.close();
  }
}

class _FakeTmdbService extends TmdbService {
  _FakeTmdbService() : super(accessToken: 'test-token');

  final searchQueries = <String>[];
  final movieDetailIds = <int>[];
  final tvDetailIds = <int>[];
  final movieDiscoverResponses = <int, Map<String, dynamic>>{};
  final tvDiscoverResponses = <int, Map<String, dynamic>>{};
  Completer<Map<String, dynamic>>? movieDetailsCompleter;
  Object? movieDetailsError;

  @override
  Future<Map<String, dynamic>> getMovieDetails(
    int id, {
    String language = 'en-US',
  }) {
    movieDetailIds.add(id);
    if (movieDetailsError != null) {
      return Future.error(movieDetailsError!);
    }
    return movieDetailsCompleter?.future ?? Future.value(_movieDetails());
  }

  @override
  Future<Map<String, dynamic>> getTvDetails(
    int id, {
    String language = 'en-US',
  }) async {
    tvDetailIds.add(id);
    return {
      'overview': 'The Expanse follows an uneasy alliance.',
      'vote_average': 8.4,
      'first_air_date': '2015-12-14',
      'number_of_seasons': 2,
      'number_of_episodes': 10,
      'status': 'Returning Series',
      'genres': [
        {'id': 18, 'name': 'Drama'},
        {'id': 10765, 'name': 'Sci-Fi & Fantasy'},
      ],
      'tagline': 'Humanity has colonized the solar system.',
    };
  }

  @override
  Future<Map<String, dynamic>> discoverMovies({
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genreId,
    int? year,
  }) async =>
      movieDiscoverResponses[page] ?? {'results': [], 'total_results': 0};

  @override
  Future<Map<String, dynamic>> discoverTv({
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genreId,
    int? year,
  }) async => tvDiscoverResponses[page] ?? {'results': [], 'total_results': 0};

  @override
  Future<Map<String, dynamic>> searchMulti(String query, {int page = 1}) async {
    searchQueries.add(query);
    return {
      'results': [
        {
          'id': 123,
          'media_type': 'movie',
          'title': 'The Hobbit',
          'poster_path': '/poster.jpg',
          'overview': 'A hobbit goes on an adventure.',
          'release_date': '2012-12-14',
          'vote_average': 7.8,
        },
        {
          'id': 124,
          'media_type': 'movie',
          'title': 'To End All War: Oppenheimer',
          'poster_path': '/second-poster.jpg',
          'overview': 'NBC News Studios · Feature Doc',
          'release_date': '2023-07-19',
          'vote_average': 7.0,
        },
        {
          'id': 125,
          'media_type': 'tv',
          'name': 'Oppenheimer (1980 TV Mini-Series)',
          'poster_path': '/third-poster.jpg',
          'overview': 'BBC Seven-part drama series',
          'first_air_date': '1980-10-28',
          'vote_average': 6.9,
        },
      ],
    };
  }
}

Map<String, dynamic> _movieDetails() => {
  'overview': 'The Story of the Hobbit',
  'tagline': 'An Unexpected Journey',
  'vote_average': 8.9,
  'release_date': '2023-07-21',
  'runtime': 121,
  'backdrop_path': '/hobbit-backdrop.jpg',
  'status': 'Released',
  'release_dates': {
    'results': [
      {
        'iso_3166_1': 'US',
        'release_dates': [
          {
            'certification': 'PG-13',
            'type': 3,
            'release_date': '2023-07-21T00:00:00.000Z',
          },
        ],
      },
    ],
  },
  'watch/providers': {
    'results': {
      'US': {
        'flatrate': [
          {'provider_name': 'Max', 'logo_path': '/max.png'},
        ],
      },
    },
  },
  'credits': {
    'crew': [
      {'name': 'Peter Jackson', 'job': 'Director'},
    ],
    'cast': [
      {
        'name': 'Martin Freeman',
        'character': 'Bilbo Baggins',
        'profile_path': '/martin.jpg',
      },
      {
        'name': 'Ian McKellen',
        'character': 'Gandalf',
        'profile_path': '/ian.jpg',
      },
    ],
  },
  'genres': [
    {'id': 12, 'name': 'Adventure'},
    {'id': 14, 'name': 'Fantasy'},
  ],
};

Map<String, dynamic> _discoveryResponse({
  required String mediaType,
  required int count,
}) {
  final results = List.generate(count, (index) {
    final id = index + 1;
    return {
      'id': id,
      if (mediaType == 'movie') 'title': 'Movie $id',
      if (mediaType == 'tv') 'name': 'Series $id',
      'poster_path': '/poster-$mediaType-$id.jpg',
      'overview': 'A TMDB catalog result.',
      if (mediaType == 'movie') 'release_date': '2025-01-01',
      if (mediaType == 'tv') 'first_air_date': '2024-01-01',
      'vote_average': 8.6,
      'vote_count': 18400,
      'genre_ids': [12, 18],
    };
  });
  return {'results': results, 'total_results': count};
}
