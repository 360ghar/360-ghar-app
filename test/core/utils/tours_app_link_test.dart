import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/utils/tours_app_link.dart';

void main() {
  const appStoreUrl = 'https://apps.apple.com/app/id1';
  const playStoreUrl = 'https://play.google.com/store/apps/details?id=tours';

  group('ToursAppLink.createTourUri', () {
    test('uses the property id on the fixed link host', () {
      expect(
        ToursAppLink.createTourUri(propertyId: 100).toString(),
        'https://api.360ghar.com/tours/create/100',
      );
    });

    test('uses "new" when the property id is null or not positive', () {
      for (final id in <int?>[null, 0, -1]) {
        final uri = ToursAppLink.createTourUri(propertyId: id);
        expect(uri.toString(), endsWith('/tours/create/new'), reason: 'propertyId: $id');
        expect(uri.toString(), 'https://api.360ghar.com/tours/create/new');
      }
      expect(ToursAppLink.createTourUri().toString(), 'https://api.360ghar.com/tours/create/new');
    });

    test('always uses https and the literal link host', () {
      final uri = ToursAppLink.createTourUri(propertyId: 7);
      expect(uri.scheme, 'https');
      expect(uri.host, ToursAppLink.linkHost);
      expect(uri.pathSegments, ['tours', 'create', '7']);
      expect(uri.hasQuery, isFalse);
      expect(uri.hasFragment, isFalse);
    });
  });

  group('ToursAppLink.storeUri', () {
    test('returns null for empty or unsafe values', () {
      for (final value in <String?>[
        null,
        '',
        '  ',
        'http://x.com',
        'javascript:alert(1)',
        'https://u:p@apps.apple.com/x',
        'apps.apple.com/app/id1',
        'tours360://create/new',
      ]) {
        expect(ToursAppLink.storeUri(value), isNull, reason: 'value: $value');
      }
    });

    test('returns an https Uri for a safe value', () {
      final uri = ToursAppLink.storeUri(appStoreUrl);
      expect(uri, isA<Uri>());
      expect(uri.toString(), appStoreUrl);
    });

    test('trims the configured value', () {
      expect(ToursAppLink.storeUri('  $appStoreUrl  ').toString(), appStoreUrl);
    });

    test('accepts an upper-case https scheme', () {
      final uri = ToursAppLink.storeUri('HTTPS://apps.apple.com/app/id1');
      expect(uri, isNotNull);
      expect(uri!.scheme, 'https');
    });
  });

  group('ToursAppLink.storeLinksFor', () {
    List<ToursStoreLink> linksFor(
      TargetPlatform platform, {
      bool isWeb = false,
      String appStore = appStoreUrl,
      String playStore = playStoreUrl,
    }) {
      return ToursAppLink.storeLinksFor(
        platform: platform,
        isWeb: isWeb,
        appStoreUrl: appStore,
        playStoreUrl: playStore,
      );
    }

    final appStoreLink = ToursStoreLink(ToursStore.appStore, Uri.parse(appStoreUrl));
    final playStoreLink = ToursStoreLink(ToursStore.playStore, Uri.parse(playStoreUrl));

    test('iOS shows the App Store only', () {
      expect(linksFor(TargetPlatform.iOS), [appStoreLink]);
    });

    test('Android shows Google Play only', () {
      expect(linksFor(TargetPlatform.android), [playStoreLink]);
    });

    test('web shows both stores, App Store first', () {
      expect(linksFor(TargetPlatform.macOS, isWeb: true), [appStoreLink, playStoreLink]);
    });

    test('web wins over the platform on iOS and Android browsers', () {
      expect(linksFor(TargetPlatform.iOS, isWeb: true), [appStoreLink, playStoreLink]);
      expect(linksFor(TargetPlatform.android, isWeb: true), [appStoreLink, playStoreLink]);
    });

    test('desktop platforms show both stores', () {
      for (final platform in [
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.fuchsia,
      ]) {
        expect(linksFor(platform), [appStoreLink, playStoreLink], reason: '$platform');
      }
    });

    test('empty values give no store links', () {
      for (final platform in TargetPlatform.values) {
        expect(
          linksFor(platform, appStore: '', playStore: ''),
          isEmpty,
          reason: '$platform',
        );
        expect(
          linksFor(platform, isWeb: true, appStore: '', playStore: ''),
          isEmpty,
          reason: 'web on $platform',
        );
      }
    });

    test('unsafe values are left out', () {
      expect(linksFor(TargetPlatform.iOS, appStore: 'http://apps.apple.com/app/id1'), isEmpty);
      expect(linksFor(TargetPlatform.android, playStore: 'javascript:alert(1)'), isEmpty);
    });

    test('only the configured store shows when one value is empty', () {
      expect(linksFor(TargetPlatform.macOS, isWeb: true, playStore: ''), [appStoreLink]);
      expect(linksFor(TargetPlatform.macOS, isWeb: true, appStore: ''), [playStoreLink]);
      expect(linksFor(TargetPlatform.iOS, appStore: ''), isEmpty);
      expect(linksFor(TargetPlatform.android, playStore: ''), isEmpty);
    });
  });

  group('ToursStoreLink', () {
    test('has value equality', () {
      final a = ToursStoreLink(ToursStore.appStore, Uri.parse(appStoreUrl));
      final b = ToursStoreLink(ToursStore.appStore, Uri.parse(appStoreUrl));
      final otherStore = ToursStoreLink(ToursStore.playStore, Uri.parse(appStoreUrl));
      final otherUri = ToursStoreLink(ToursStore.appStore, Uri.parse(playStoreUrl));

      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(otherStore));
      expect(a, isNot(otherUri));
    });
  });
}
