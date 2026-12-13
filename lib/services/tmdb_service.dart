import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_keys.dart';
import '../models/watchlist_entry.dart';

class TmdbService {
  TmdbService({http.Client? client, String? accessToken})
    : _client = client ?? http.Client(),
      _ownsClient = client == null,
      _accessToken = accessToken ?? ApiKeys.tmdbAccessToken;

  static const _baseUrl = 'api.themoviedb.org';
  final http.Client _client;
  final bool _ownsClient;
  final String _accessToken;

  Future<Map<String, dynamic>> searchMulti(String query, {int page = 1}) {
    return _get('/3/search/multi', {
      'query': query,
      'page': '$page',
      'include_adult': 'false',
    });
  }

  static List<WatchlistEntry> entriesFromSearchResponse(
    Map<String, dynamic> response,
  ) {
    final results = response['results'];
    if (results is! List) {
      throw const FormatException('TMDB search response has no results.');
    }

    final entries = <WatchlistEntry>[];
    for (final item in results) {
      if (item is! Map) continue;
      final data = Map<String, dynamic>.from(item);
      final mediaType = switch (data['media_type']) {
        'movie' => 'Movie',
        'tv' => 'Series',
        _ => null,
      };
      final id = data['id'];
      final title = data['title'] ?? data['name'];
      if (mediaType == null ||
          id is! num ||
          title is! String ||
          title.trim().isEmpty) {
        continue;
      }

      final date = data['release_date'] ?? data['first_air_date'];
      entries.add(
        WatchlistEntry(
          entryId: 'tmdb-${mediaType.toLowerCase()}-$id',
          catalogId: null,
          tmdbId: id.toString(),
          title: title,
          mediaType: mediaType,
          status: 'Want to Watch',
          posterUrl: _imageUrl(data['poster_path'], 'w500'),
          backdropUrl: _imageUrl(data['backdrop_path'], 'w780'),
          synopsis: data['overview'] is String
              ? data['overview'] as String
              : null,
          releaseDate: date is String ? DateTime.tryParse(date) : null,
          isManual: false,
          tmdbRating: (data['vote_average'] as num?)?.toDouble(),
        ),
      );
    }
    return entries;
  }

  Future<Map<String, dynamic>> discoverMovies({
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genreId,
    int? year,
  }) {
    return _discover('/3/discover/movie', page, sortBy, genreId, year);
  }

  Future<Map<String, dynamic>> discoverTv({
    int page = 1,
    String sortBy = 'popularity.desc',
    int? genreId,
    int? year,
  }) {
    return _discover('/3/discover/tv', page, sortBy, genreId, year);
  }

  Future<Map<String, dynamic>> getMovieDetails(
    int id, {
    String language = 'en-US',
  }) {
    return _get('/3/movie/$id', {
      'language': language,
      'append_to_response': 'credits,watch/providers,release_dates',
    });
  }

  Future<Map<String, dynamic>> getTvDetails(
    int id, {
    String language = 'en-US',
  }) {
    return _get('/3/tv/$id', {
      'language': language,
      'append_to_response': 'credits,watch/providers,content_ratings',
    });
  }

  Future<Map<String, dynamic>> _discover(
    String path,
    int page,
    String sortBy,
    int? genreId,
    int? year,
  ) {
    final yearField = path.endsWith('/tv')
        ? 'first_air_date_year'
        : 'primary_release_year';
    return _get(path, {
      'page': '$page',
      'sort_by': sortBy,
      if (genreId != null) 'with_genres': '$genreId',
      if (year != null) yearField: '$year',
    });
  }

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, String> parameters,
  ) async {
    if (_accessToken.isEmpty ||
        _accessToken == 'YOUR_TMDB_API_READ_ACCESS_TOKEN') {
      throw StateError('Set TMDB_ACCESS_TOKEN before making TMDB requests.');
    }

    final uri = Uri.https(_baseUrl, path, parameters);
    final response = await _client.get(
      uri,
      headers: {
        'accept': 'application/json',
        'authorization': 'Bearer $_accessToken',
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw TmdbApiException(response.statusCode, response.body);
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('TMDB returned a non-object response.');
    }
    return decoded;
  }

  static String? _imageUrl(Object? path, String size) {
    if (path is! String || path.isEmpty) return null;
    return 'https://image.tmdb.org/t/p/$size$path';
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class TmdbApiException implements Exception {
  const TmdbApiException(this.statusCode, this.responseBody);

  final int statusCode;
  final String responseBody;

  @override
  String toString() =>
      'TMDB request failed with status $statusCode: $responseBody';
}
