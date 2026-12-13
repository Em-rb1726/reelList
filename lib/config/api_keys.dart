abstract final class ApiKeys {
  static const tmdbAccessToken = String.fromEnvironment(
    'TMDB_ACCESS_TOKEN',
    defaultValue: 'YOUR_TMDB_API_READ_ACCESS_TOKEN',
  );
}
