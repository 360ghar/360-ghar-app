import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:ghar360/core/config/app_config.dart';
import 'package:ghar360/core/firebase/firebase_runtime_state.dart';
import 'package:ghar360/core/utils/debug_logger.dart';

class RemoteConfigService {
  static FirebaseRemoteConfig get _rc => FirebaseRemoteConfig.instance;

  static Future<void> initializeAndFetch() async {
    if (!FirebaseRuntimeState.isReady) {
      DebugLogger.debug('Remote Config init skipped: Firebase is not ready');
      return;
    }
    try {
      await _rc.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 15),
          minimumFetchInterval: kReleaseMode
              ? const Duration(hours: 1)
              : const Duration(minutes: 1),
        ),
      );
      await _rc.fetchAndActivate();
      DebugLogger.startup('Remote Config fetched.');
    } catch (e, st) {
      DebugLogger.warning('Remote Config init failed', e, st);
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Feature Toggles
  // ─────────────────────────────────────────────────────────────────────────
  // Each toggle is its Remote Config value once the server sent one, in this session or an earlier
  // one. A toggle the server never set keeps its env flag.
  static bool get analyticsEnabled =>
      _toggle('analytics_enabled', _config?.firebaseAnalytics ?? false);
  static bool get performanceEnabled =>
      _toggle('performance_enabled', _config?.firebasePerformance ?? false);
  static bool get crashlyticsEnabled =>
      _toggle('crashlytics_enabled', _config?.firebaseCrashlytics ?? true);
  static bool get iamEnabled => _toggle('iam_enabled', _config?.firebaseIam ?? false);

  static AppConfig? get _config => AppConfig.isInitialized ? AppConfig.instance : null;

  static bool _toggle(String key, bool envFlag) {
    if (!FirebaseRuntimeState.isReady) return envFlag;
    try {
      final value = _rc.getValue(key);
      return value.source == ValueSource.valueRemote ? value.asBool() : envFlag;
    } catch (e, st) {
      DebugLogger.warning('Remote Config read failed for "$key"', e, st);
      return envFlag;
    }
  }
}
