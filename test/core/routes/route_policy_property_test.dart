import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/data/models/auth_status.dart';
import 'package:ghar360/core/routes/app_routes.dart';
import 'package:ghar360/core/routes/route_policy.dart';

import '../../helpers/seeded_cases.dart';

/// Every path the router can hold: the app's own routes plus the parameterised public ones.
const _paths = {
  '/',
  AppRoutes.splash,
  ...authEntryPaths,
  ...authGatePaths,
  ...protectedPaths,
  AppRoutes.dashboard,
  AppRoutes.discover,
  AppRoutes.explore,
  AppRoutes.propertyDetails,
  AppRoutes.tour,
  AppRoutes.help,
  AppRoutes.about,
  AppRoutes.tools,
  AppRoutes.areaConverter,
  AppRoutes.loanEligibility,
  AppRoutes.emiCalculator,
  AppRoutes.carpetArea,
  AppRoutes.documentChecklist,
  AppRoutes.capitalGains,
  '/property/42',
  '/p/42?tour=1',
  '/policy/privacy-policy',
  '/property-details?id=12',
  '/tour?url=https%3A%2F%2Fkuula.co%2Fshare%2Fa',
  '/unknown',
};

String _withReturn(String path, String? from) {
  if (from == null) return path;
  final uri = Uri.parse(path);
  return uri.replace(queryParameters: {...uri.queryParameters, 'from': from}).toString();
}

void main() {
  test('the auth redirect settles for every status, route and return target', () {
    // Exhaustive: the redirect must reach a fixed point, or go_router loops.
    for (final status in AuthStatus.values) {
      for (final onboardingComplete in [false, true]) {
        for (final path in _paths) {
          for (final from in [null, ..._paths, 'https://evil.example/', '//evil.example']) {
            final start = _withReturn(path, from);
            final reason = '$status onboarding=$onboardingComplete $start';
            var location = Uri.parse(start);
            var hops = 0;
            while (true) {
              final next = authRedirect(
                status: status,
                onboardingComplete: onboardingComplete,
                location: location,
              );
              if (next == null) break;
              expect(next, startsWith('/'), reason: reason);
              expect(next, isNot(startsWith('//')), reason: reason);
              expect(++hops, lessThanOrEqualTo(3), reason: 'redirect loop: $reason');
              location = Uri.parse(next);
            }
            if (status != AuthStatus.authenticated) {
              expect(protectedPaths, isNot(contains(location.path)), reason: reason);
            }
            if (status == AuthStatus.authenticated) {
              expect(authEntryPaths, isNot(contains(location.path)), reason: reason);
              expect(authGatePaths, isNot(contains(location.path)), reason: reason);
            }
          }
        }
      }
    }
  });

  test(
    'a return location is a known internal path and cleaning it twice changes nothing',
    () async {
      await forSeededCases((random) async {
        final raw = _anyLocation(random);
        final safe = safeReturnLocation(raw);
        if (safe == null) return;
        final uri = Uri.parse(safe);
        expect(safe, allOf(startsWith('/'), isNot(startsWith('//')), isNot(contains(r'\'))));
        expect(uri.hasScheme || uri.hasAuthority || uri.hasFragment, isFalse, reason: raw);
        expect(uri.queryParameters.keys, isNot(contains('from')), reason: raw);
        expect(uri.queryParameters.values, isNot(contains('secret')), reason: raw);
        expect(authEntryPaths.union(authGatePaths), isNot(contains(uri.path)), reason: raw);
        expect(safeReturnLocation(safe), safe, reason: raw);
      }, count: 3000);
    },
  );

  test('a push opens nothing or a location that is already safe', () async {
    await forSeededCases((random) async {
      Object? value() => switch (random.nextInt(6)) {
        0 => random.nextInt(100) - 5,
        1 => null,
        2 => [_anyLocation(random)],
        3 => '${random.nextInt(100) - 5}',
        4 => random.nextBool() ? 'visit_reminder' : 'made_up',
        _ => _anyLocation(random),
      };
      final payload = {
        for (final key in ['route', 'property_id', 'type_key', '_meta'])
          if (random.nextBool()) key: value(),
      };
      final destination = notificationDestination(payload);
      if (destination != null) {
        expect(safeReturnLocation(destination), destination, reason: '$payload');
      }
    }, count: 3000);
  });
}

String _anyLocation(Random random) {
  T pick<T>(List<T> from) => from[random.nextInt(from.length)];
  final prefix = pick(['', '', '', '', '/', r'\', 'https://evil.example', 'javascript:', '//evil']);
  final path = pick([
    ..._paths,
    '/property/${random.nextInt(1 << 32)}${pick(['', '0' * 12])}',
    '/property/-1',
    '/property/4%32',
    '/%2F%2Fevil.example',
    '/../likes',
    '/policy/${pick(['a-b', 'A', '%2e%2e', ''])}',
    '/property-details?id=${random.nextInt(5) - 1}',
    '/assistant?conversation=${pick(['7', 'a b', 'x' * 200])}',
    '/tour?url=${Uri.encodeComponent(pick(['https://kuula.co/a?b=c&d', 'javascript:x', '//h/a']))}',
  ]);
  final extra = pick(['', '', 'token=secret', 'from=%2Flikes', 'from=//evil', '%', 'title=%20A']);
  final glue = path.contains('?') ? '&' : '?';
  return '$prefix$path${extra.isEmpty ? '' : '$glue$extra'}${pick(['', '', '#x', ' '])}';
}
