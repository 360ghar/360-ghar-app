import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/config/app_config.dart';

void main() {
  tearDown(() {
    AppConfig.resetForTest();
  });

  group('AppConfig', () {
    test('initialize with overrides sets values', () {
      AppConfig.initialize(
        overrides: {
          'API_BASE_URL': 'https://example.test',
          'SUPABASE_URL': 'https://supabase.test',
          'SUPABASE_PUBLISHABLE_KEY': 'pub-key',
          'GOOGLE_PLACES_API_KEY': 'places-key',
          'DEBUG_MODE': 'true',
          'LOG_API_CALLS': 'false',
        },
      );

      final config = AppConfig.instance;
      expect(config.apiBaseUrl, 'https://example.test');
      expect(config.supabaseUrl, 'https://supabase.test');
      expect(config.supabasePublishableKey, 'pub-key');
      expect(config.googlePlacesApiKey, 'places-key');
      expect(config.debugMode, isTrue);
      expect(config.logApiCalls, isFalse);
    });

    test('toString does not leak secret material', () {
      AppConfig.initialize(
        overrides: {
          'SUPABASE_URL': 'https://supabase.test',
          'SUPABASE_PUBLISHABLE_KEY': 'super-secret-key',
          'GOOGLE_PLACES_API_KEY': 'places-secret',
        },
      );

      final text = AppConfig.instance.toString();
      expect(text, isNot(contains('super-secret-key')));
      expect(text, isNot(contains('places-secret')));
      expect(text, contains('supabaseConfigured: true'));
      expect(text, contains('placesKeyConfigured: true'));
    });

    test('instance throws before initialize', () {
      AppConfig.resetForTest();
      expect(() => AppConfig.instance, throwsStateError);
    });

    test('API_TIMEOUT_SECONDS is read and bounded', () {
      AppConfig.initialize(overrides: const {});
      expect(AppConfig.instance.apiTimeoutSeconds, 15);
      AppConfig.initialize(overrides: const {'API_TIMEOUT_SECONDS': '30'});
      expect(AppConfig.instance.apiTimeoutSeconds, 30);
      AppConfig.initialize(overrides: const {'API_TIMEOUT_SECONDS': '600'});
      expect(AppConfig.instance.apiTimeoutSeconds, 60);
      AppConfig.initialize(overrides: const {'API_TIMEOUT_SECONDS': 'soon'});
      expect(AppConfig.instance.apiTimeoutSeconds, 15);
    });

    test('analytics and performance default to privacy-off', () {
      AppConfig.initialize(overrides: const {});
      final config = AppConfig.instance;
      expect(config.firebaseAnalytics, isFalse);
      expect(config.firebasePerformance, isFalse);
    });

    test('debugEnv fills keys when overrides and defines are empty', () {
      AppConfig.initialize(
        overrides: const {},
        debugEnv: {
          'SUPABASE_URL': 'https://from-debug-env.test',
          'SUPABASE_PUBLISHABLE_KEY': 'debug-pub-key',
          'API_BASE_URL': 'https://api-from-debug.test',
        },
      );

      final config = AppConfig.instance;
      expect(config.supabaseUrl, 'https://from-debug-env.test');
      expect(config.supabasePublishableKey, 'debug-pub-key');
      expect(config.apiBaseUrl, 'https://api-from-debug.test');
    });

    test('explicit overrides win over debugEnv', () {
      AppConfig.initialize(
        overrides: {
          'SUPABASE_URL': 'https://override.test',
          'SUPABASE_PUBLISHABLE_KEY': 'override-key',
        },
        debugEnv: {
          'SUPABASE_URL': 'https://from-debug-env.test',
          'SUPABASE_PUBLISHABLE_KEY': 'debug-pub-key',
        },
      );

      final config = AppConfig.instance;
      expect(config.supabaseUrl, 'https://override.test');
      expect(config.supabasePublishableKey, 'override-key');
    });

    test('360 Tours store URLs are empty by default', () {
      AppConfig.initialize(debugEnv: const {});

      final config = AppConfig.instance;
      expect(config.toursAppStoreUrl, isEmpty);
      expect(config.toursPlayStoreUrl, isEmpty);
    });

    test('360 Tours store URLs are read from overrides', () {
      AppConfig.initialize(
        overrides: const {
          'TOURS_APP_STORE_URL': ' https://apps.apple.com/app/id1 ',
          'TOURS_PLAY_STORE_URL': 'https://play.google.com/store/apps/details?id=tours',
        },
        debugEnv: const {},
      );

      final config = AppConfig.instance;
      expect(config.toursAppStoreUrl, 'https://apps.apple.com/app/id1');
      expect(config.toursPlayStoreUrl, 'https://play.google.com/store/apps/details?id=tours');
    });

    test('360 Tours store URLs are read from debugEnv', () {
      AppConfig.initialize(
        overrides: const {},
        debugEnv: const {
          'TOURS_APP_STORE_URL': 'https://apps.apple.com/app/id2',
          'TOURS_PLAY_STORE_URL': 'https://play.google.com/store/apps/details?id=dev',
        },
      );

      final config = AppConfig.instance;
      expect(config.toursAppStoreUrl, 'https://apps.apple.com/app/id2');
      expect(config.toursPlayStoreUrl, 'https://play.google.com/store/apps/details?id=dev');
    });
  });
}
