// test/core/utils/webview_helper_test.dart
//
// Unit tests for [WebViewHelper].

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/utils/webview_helper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Helper that forces a non-Android target platform for the duration of a
  /// single test. This avoids the Android-specific pigeon channel path in
  /// [WebViewHelper.createBaseController] (which makes async platform calls
  /// that fail in the test host and leak errors after test completion).
  ///
  /// The override is registered with [addTearDown] so it is cleared BEFORE the
  /// Flutter test framework's `_verifyInvariants` check (which asserts all
  /// foundation debug vars are unset between tests).
  void useNonAndroidPlatform() {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  // ── createInteractiveGestureRecognizers ──────────────────────────────────

  group('WebViewHelper.createInteractiveGestureRecognizers', () {
    test('returns a non-empty set', () {
      final recognizers = WebViewHelper.createInteractiveGestureRecognizers();
      expect(recognizers, isNotEmpty);
      expect(recognizers.length, 1);
    });

    test('returns a set containing a Factory<OneSequenceGestureRecognizer>', () {
      final recognizers = WebViewHelper.createInteractiveGestureRecognizers();
      final factory = recognizers.first;
      expect(factory, isA<Factory<OneSequenceGestureRecognizer>>());
    });

    test('the factory produces an EagerGestureRecognizer', () {
      final recognizers = WebViewHelper.createInteractiveGestureRecognizers();
      final recognizer = recognizers.first.constructor();
      expect(recognizer, isA<EagerGestureRecognizer>());
    });

    test('returns a new set instance on each call', () {
      final a = WebViewHelper.createInteractiveGestureRecognizers();
      final b = WebViewHelper.createInteractiveGestureRecognizers();
      expect(identical(a, b), isFalse);
      expect(a.length, b.length);
    });
  });

  // ── createBaseController (no platform → throws) ──────────────────────────

  group('WebViewHelper.createBaseController', () {
    test('throws when WebView platform is not registered (test env)', () {
      useNonAndroidPlatform();
      expect(() => WebViewHelper.createBaseController(), throwsA(isA<Object>()));
    });
  });
}
