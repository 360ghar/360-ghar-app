import 'package:firebase_analytics/firebase_analytics.dart';

import 'package:ghar360/core/firebase/firebase_initializer.dart';
import 'package:ghar360/core/firebase/remote_config_service.dart';
import 'package:ghar360/core/utils/debug_logger.dart';

class AnalyticsService {
  static bool get _enabled =>
      FirebaseInitializer.isFirebaseReady && RemoteConfigService.analyticsEnabled;

  static FirebaseAnalytics? get _analytics {
    if (!FirebaseInitializer.isFirebaseReady) return null;
    try {
      return FirebaseAnalytics.instance;
    } catch (e, st) {
      DebugLogger.warning('Analytics instance unavailable', e, st);
      return null;
    }
  }

  static Future<void> setUserId(String? userId) async {
    final analytics = _analytics;
    if (!_enabled || analytics == null) return;
    try {
      await analytics.setUserId(id: userId);
    } catch (e, st) {
      DebugLogger.warning('Analytics setUserId failed', e, st);
    }
  }

  static Future<void> logVital(String name, {Map<String, Object>? params}) async {
    final analytics = _analytics;
    if (!_enabled || analytics == null) return;
    try {
      await analytics.logEvent(name: name, parameters: params);
      DebugLogger.debug('Analytics event recorded');
    } catch (e, st) {
      DebugLogger.warning('Analytics logEvent failed', e, st);
    }
  }

  static Future<void> likeProperty(String propertyId) =>
      logVital('property_like', params: {'id': propertyId});

  static Future<void> appLaunchComplete({required int durationMs}) =>
      logVital('app_launch_complete', params: {'duration_ms': durationMs});
}
