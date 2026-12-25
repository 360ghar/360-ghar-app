import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/data/models/popular_city.dart';
import 'package:ghar360/core/services/google_places_service.dart';
import '../../../helpers/seeded_cases.dart';

void main() {
  group('PopularCity', () {
    test('defaults include Gurgaon, Noida, and Delhi', () {
      final names = PopularCity.defaults.map((c) => c.name).toSet();
      expect(names, containsAll(['Gurgaon', 'Noida', 'Delhi']));
    });

    test('matchesQuery finds Gurgaon via Gurugram alias', () {
      final city = PopularCity.defaults.firstWhere((c) => c.name == 'Gurgaon');
      expect(city.matchesQuery('gurgaon'), isTrue);
      expect(city.matchesQuery('Gurugram'), isTrue);
      expect(city.matchesQuery('xyz'), isFalse);
    });

    test('suggestionsForQuery returns all when query empty', () {
      expect(PopularCity.suggestionsForQuery(''), hasLength(PopularCity.defaults.length));
    });

    test('suggestionsForQuery filters by name', () {
      final results = PopularCity.suggestionsForQuery('noi');
      expect(results, hasLength(1));
      expect(results.first.mainText, 'Noida');
      expect(PopularCity.isPopularPlaceId(results.first.placeId), isTrue);
    });

    test('mergeWithRemote puts popular cities first and de-dupes', () {
      final remote = [
        const PlaceSuggestion(
          placeId: 'google-1',
          description: 'Noida, Uttar Pradesh, India',
          mainText: 'Noida',
          secondaryText: 'Uttar Pradesh, India',
        ),
        const PlaceSuggestion(
          placeId: 'google-2',
          description: 'Sector 18, Noida',
          mainText: 'Sector 18',
          secondaryText: 'Noida, Uttar Pradesh',
        ),
        const PlaceSuggestion(
          placeId: 'google-3',
          description: 'Greater Noida, Uttar Pradesh, India',
          mainText: 'Greater Noida',
          secondaryText: 'Uttar Pradesh, India',
        ),
      ];

      final merged = PopularCity.mergeWithRemote('noi', remote);
      expect(merged.first.mainText, 'Noida');
      expect(PopularCity.isPopularPlaceId(merged.first.placeId), isTrue);
      // Exact mainText de-dupe only vs popular — not substring matches.
      expect(merged.where((s) => s.mainText == 'Noida'), hasLength(1));
      expect(merged.any((s) => s.mainText == 'Sector 18'), isTrue);
      expect(merged.any((s) => s.mainText == 'Greater Noida'), isTrue);
    });

    test('mergeWithRemote keeps distinct remotes that share mainText', () {
      final remote = [
        const PlaceSuggestion(
          placeId: 'google-a',
          description: 'Green Park, Delhi',
          mainText: 'Green Park',
          secondaryText: 'Delhi',
        ),
        const PlaceSuggestion(
          placeId: 'google-b',
          description: 'Green Park, Gurgaon',
          mainText: 'Green Park',
          secondaryText: 'Gurgaon',
        ),
      ];

      // No popular-city collision with "Green Park".
      final merged = PopularCity.mergeWithRemote('green', remote);
      expect(merged.where((s) => s.mainText == 'Green Park'), hasLength(2));
      expect(merged.map((s) => s.placeId), containsAll(['google-a', 'google-b']));
    });

    test('buildSuggestionsList exposes header when remote empty', () {
      final list = PopularCity.buildSuggestionsList('', const []);
      expect(list.showPopularHeader, isTrue);
      expect(list.suggestionAt(0), isNull);
      expect(list.suggestionAt(1)?.mainText, isNotEmpty);
      expect(list.listItemCount, PopularCity.defaults.length + 1);
    });
  });

  test(
    'merging drops only blank rows and exact popular names, and keeps the rest in order',
    () async {
      await forSeededCases((random) async {
        const names = ['Noida', 'Greater Noida', ' noida ', 'Sector 62', 'Sector 62', 'Delhi', ''];
        const queries = ['', 'noi', 'gurugram', 'ncr', 'pune'];
        final query = queries[random.nextInt(queries.length)];
        final remote = [
          for (var i = random.nextInt(8); i > 0; i--)
            PlaceSuggestion(
              placeId: 'r$i',
              description: '',
              mainText: names[random.nextInt(names.length)],
              secondaryText: '',
            ),
        ];
        final popular = PopularCity.matching(query).map((city) => city.name.toLowerCase()).toSet();
        final list = PopularCity.buildSuggestionsList(query, remote);
        expect(
          list.suggestions.take(popular.length).map((row) => row.mainText.toLowerCase()),
          popular,
        );
        expect(list.suggestions.skip(popular.length).map((row) => row.placeId), [
          for (final row in remote)
            if (popular.isEmpty ||
                (row.mainText.isNotEmpty && !popular.contains(row.mainText.trim().toLowerCase())))
              row.placeId,
        ], reason: query);
        expect(
          [for (var i = 0; i < list.listItemCount; i++) list.suggestionAt(i)].nonNulls,
          list.suggestions,
        );
      }, count: 500);
    },
  );
}
