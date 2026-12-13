import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_project/services/tmdb_service.dart';

void main() {
  test('searches TMDB multi-search with a bearer token', () async {
    final requests = <http.Request>[];
    final service = TmdbService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({'results': []}), 200);
      }),
      accessToken: 'test-token',
    );

    final response = await service.searchMulti('Dune');

    expect(response['results'], isEmpty);
    expect(requests.single.url.path, '/3/search/multi');
    expect(requests.single.url.queryParameters['query'], 'Dune');
    expect(requests.single.headers['authorization'], 'Bearer test-token');
  });

  test('uses the TV-specific discovery year parameter', () async {
    final requests = <http.Request>[];
    final service = TmdbService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({'results': []}), 200);
      }),
      accessToken: 'test-token',
    );

    await service.discoverTv(year: 2025);

    expect(requests.single.url.path, '/3/discover/tv');
    expect(requests.single.url.queryParameters['first_air_date_year'], '2025');
    expect(
      requests.single.url.queryParameters.containsKey('primary_release_year'),
      isFalse,
    );
  });

  test('requests rich movie and TV detail sections', () async {
    final requests = <http.Request>[];
    final service = TmdbService(
      client: MockClient((request) async {
        requests.add(request);
        return http.Response(jsonEncode({}), 200);
      }),
      accessToken: 'test-token',
    );

    await service.getMovieDetails(123);
    await service.getTvDetails(456);

    expect(requests[0].url.path, '/3/movie/123');
    expect(
      requests[0].url.queryParameters['append_to_response'],
      'credits,watch/providers,release_dates',
    );
    expect(requests[1].url.path, '/3/tv/456');
    expect(
      requests[1].url.queryParameters['append_to_response'],
      'credits,watch/providers,content_ratings',
    );
  });

  test('reports an unset TMDB token without sending a request', () async {
    final service = TmdbService(
      client: MockClient((_) async {
        fail('A request must not be sent without a TMDB token.');
      }),
    );

    await expectLater(service.searchMulti('Dune'), throwsA(isA<StateError>()));
  });
}
