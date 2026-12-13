import 'package:cloud_firestore/cloud_firestore.dart';

class WatchlistEntry {
  const WatchlistEntry({
    required this.entryId,
    required this.catalogId,
    required this.tmdbId,
    required this.title,
    required this.mediaType,
    required this.status,
    required this.posterUrl,
    required this.synopsis,
    required this.releaseDate,
    required this.isManual,
    this.backdropUrl,
    this.posterBase64,
    this.runtimeMinutes,
    this.director,
    this.tmdbRating,
    this.rating,
    this.reviewNotes,
    this.isRewatch = false,
    this.containsSpoilers = false,
    this.watchedDate,
    this.isFavorite = false,
    this.screeningFormat,
    this.venue,
    this.createdAt,
    this.tags = const [],
    this.reminderEnabled = false,
    this.reminderDate,
  }) : assert(rating == null || (rating >= 1 && rating <= 10));

  final String entryId;
  final String? catalogId;
  final String? tmdbId;
  final String title;
  final String mediaType;
  final String status;
  final String? posterUrl;
  final String? synopsis;
  final DateTime? releaseDate;
  final bool isManual;
  final String? backdropUrl;
  final String? posterBase64;
  final int? runtimeMinutes;
  final String? director;
  final double? tmdbRating;
  final double? rating;
  final String? reviewNotes;
  final bool isRewatch;
  final bool containsSpoilers;
  final DateTime? watchedDate;
  final bool isFavorite;
  final String? screeningFormat;
  final String? venue;
  final DateTime? createdAt;
  final List<String> tags;
  final bool reminderEnabled;
  final DateTime? reminderDate;

  factory WatchlistEntry.fromMap(Map<String, dynamic> map) => WatchlistEntry(
    entryId: map['entry_id'] as String,
    catalogId: map['catalog_id'] as String?,
    tmdbId: map['tmdb_id'] as String?,
    title: map['title'] as String,
    mediaType: map['media_type'] as String,
    status: map['status'] as String,
    posterUrl: map['poster_url'] as String?,
    synopsis: map['synopsis'] as String?,
    releaseDate: _dateTimeFrom(map['release_date']),
    isManual: map['is_manual'] as bool,
    backdropUrl: map['backdrop_url'] as String?,
    posterBase64: (map['posterBase64'] ?? map['poster_base64']) as String?,
    runtimeMinutes: (map['runtime_minutes'] as num?)?.toInt(),
    director: map['director'] as String?,
    tmdbRating: (map['tmdb_rating'] as num?)?.toDouble(),
    rating: (map['rating'] as num?)?.toDouble(),
    reviewNotes: map['review_notes'] as String?,
    isRewatch: map['is_rewatch'] as bool? ?? false,
    containsSpoilers: map['contains_spoilers'] as bool? ?? false,
    watchedDate: _dateTimeFrom(map['watched_date']),
    isFavorite: map['is_favorite'] as bool? ?? false,
    screeningFormat: map['screening_format'] as String?,
    venue: map['venue'] as String?,
    createdAt: _dateTimeFrom(map['created_at']),
    tags: List<String>.from(map['tags'] as List? ?? const []),
    reminderEnabled: map['reminder_enabled'] as bool? ?? false,
    reminderDate: _dateTimeFrom(map['reminder_date']),
  );

  Map<String, dynamic> toMap() => {
    'entry_id': entryId,
    'catalog_id': catalogId,
    'tmdb_id': tmdbId,
    'title': title,
    'media_type': mediaType,
    'status': status,
    'poster_url': posterUrl,
    'synopsis': synopsis,
    'release_date': releaseDate,
    'is_manual': isManual,
    'backdrop_url': backdropUrl,
    if (isManual && (posterBase64?.isNotEmpty ?? false))
      'posterBase64': posterBase64,
    'runtime_minutes': runtimeMinutes,
    'director': director,
    'tmdb_rating': tmdbRating,
    'rating': rating,
    'review_notes': reviewNotes,
    'is_rewatch': isRewatch,
    'contains_spoilers': containsSpoilers,
    'watched_date': watchedDate,
    'is_favorite': isFavorite,
    'screening_format': screeningFormat,
    'venue': venue,
    'created_at': createdAt,
    'tags': tags,
    'reminder_enabled': reminderEnabled,
    'reminder_date': reminderDate,
  };

  static DateTime? _dateTimeFrom(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is Timestamp) return value.toDate();
    if (value is String) return DateTime.parse(value);
    throw FormatException('Unsupported date value: $value');
  }
}
