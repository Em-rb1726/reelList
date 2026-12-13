import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_project/models/watchlist_entry.dart';

void main() {
  test('serializes every Watchlist_Entry ERD field', () {
    final entry = WatchlistEntry(
      entryId: 'entry-1',
      catalogId: null,
      tmdbId: '872585',
      title: 'Oppenheimer',
      mediaType: 'Movie',
      status: 'Want to Watch',
      posterUrl: 'https://example.com/poster.jpg',
      synopsis: 'A historical drama.',
      releaseDate: DateTime.utc(2023, 7, 21),
      isManual: false,
    );

    final serialized = entry.toMap();
    expect(serialized.keys.toSet(), {
      'entry_id',
      'catalog_id',
      'tmdb_id',
      'title',
      'media_type',
      'status',
      'poster_url',
      'synopsis',
      'release_date',
      'is_manual',
      'backdrop_url',
      'runtime_minutes',
      'director',
      'tmdb_rating',
      'rating',
      'review_notes',
      'is_rewatch',
      'contains_spoilers',
      'watched_date',
      'is_favorite',
      'screening_format',
      'venue',
      'created_at',
      'tags',
      'reminder_enabled',
      'reminder_date',
    });
    expect(WatchlistEntry.fromMap(serialized).toMap(), serialized);
  });

  test('round-trips rating and watch-history fields', () {
    final entry = WatchlistEntry(
      entryId: 'history-1',
      catalogId: null,
      tmdbId: '872585',
      title: 'Oppenheimer',
      mediaType: 'Movie',
      status: 'Watched',
      posterUrl: null,
      synopsis: null,
      releaseDate: null,
      isManual: false,
      rating: 9.5,
      reviewNotes: 'A remarkable film.',
      isRewatch: true,
      containsSpoilers: true,
      watchedDate: DateTime.utc(2024, 1, 1),
      isFavorite: true,
      screeningFormat: 'IMAX 70mm',
      venue: 'Local cinema',
      tags: const ['Must Watch in IMAX'],
      reminderEnabled: true,
      reminderDate: DateTime.utc(2024, 1, 2, 9),
    );

    final restored = WatchlistEntry.fromMap(entry.toMap());
    expect(restored.rating, 9.5);
    expect(restored.reviewNotes, 'A remarkable film.');
    expect(restored.isRewatch, isTrue);
    expect(restored.containsSpoilers, isTrue);
    expect(restored.watchedDate, DateTime.utc(2024, 1, 1));
    expect(restored.isFavorite, isTrue);
    expect(restored.screeningFormat, 'IMAX 70mm');
    expect(restored.venue, 'Local cinema');
    expect(restored.tags, ['Must Watch in IMAX']);
    expect(restored.reminderEnabled, isTrue);
    expect(restored.reminderDate, DateTime.utc(2024, 1, 2, 9));
  });

  test('round-trips Base64 poster data for manual entries', () {
    final entry = WatchlistEntry(
      entryId: 'manual-1',
      catalogId: null,
      tmdbId: null,
      title: 'Local Film',
      mediaType: 'Movie',
      status: 'Want to Watch',
      posterUrl: null,
      posterBase64: 'aGVsbG8=',
      synopsis: null,
      releaseDate: null,
      isManual: true,
    );

    final serialized = entry.toMap();
    expect(serialized['posterBase64'], 'aGVsbG8=');
    expect(WatchlistEntry.fromMap(serialized).posterBase64, 'aGVsbG8=');
  });
}
