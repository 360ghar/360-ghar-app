import 'dart:async';

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:ghar360/core/firebase/firebase_runtime_state.dart';
import 'package:ghar360/core/utils/debug_logger.dart';

class RemoteConfigService {
  static FirebaseRemoteConfig get _rc => FirebaseRemoteConfig.instance;

  static const _defaults = <String, dynamic>{
    'analytics_enabled': false,
    'performance_enabled': false,
    'crashlytics_enabled': true,
    'iam_enabled': false,
  };

  /// Whether the toggles below hold values from the server: from this fetch, or from an earlier
  /// session when this one fails.
  static Future<bool> initializeAndFetch() async {
    if (!FirebaseRuntimeState.isReady) {
      DebugLogger.debug('Remote Config init skipped: Firebase is not ready');
      return false;
    }
    try {
      await _rc.setDefaults(_defaults);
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
      return true;
    } catch (e, st) {
      DebugLogger.warning('Remote Config init failed', e, st);
    }
    try {
      return _rc.getAll().values.any((value) => value.source == ValueSource.valueRemote);
    } catch (e, st) {
      DebugLogger.warning('Remote Config values could not be read', e, st);
      return false;
    }
  }

  // ─────────────────────────────────────────────────────────────────────────
  // Feature Toggles
  // ─────────────────────────────────────────────────────────────────────────
  static bool get analyticsEnabled => _getBool('analytics_enabled');
  static bool get performanceEnabled => _getBool('performance_enabled');
  static bool get crashlyticsEnabled => _getBool('crashlytics_enabled');
  static bool get iamEnabled => _getBool('iam_enabled');

  static bool _getBool(String key) {
    if (!FirebaseRuntimeState.isReady) {
      return (_defaults[key] as bool?) ?? false;
    }

    try {
      return _rc.getBool(key);
    } catch (e, st) {
      DebugLogger.warning('Remote Config bool read failed for "$key"', e, st);
      return (_defaults[key] as bool?) ?? false;
    }
  }
}
