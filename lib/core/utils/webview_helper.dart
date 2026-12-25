import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:ghar360/core/utils/debug_logger.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

class WebViewHelper {
  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Returns a [WebViewController] configured with platform specific defaults
  /// (hybrid composition on Android) so gesture handling works consistently.
  static WebViewController createBaseController() {
    final PlatformWebViewControllerCreationParams params = _isAndroid
        ? AndroidWebViewControllerCreationParams()
        : const PlatformWebViewControllerCreationParams();

    final controller = WebViewController.fromPlatformCreationParams(params);

    if (_isAndroid) {
      unawaited(
        AndroidWebViewController.enableDebugging(kDebugMode).catchError((
          Object error,
          StackTrace stack,
        ) {
          DebugLogger.warning('WebView debug setting failed', error.runtimeType, stack);
        }),
      );
    }

    return controller;
  }

  /// Builds a gesture recognizer set that eagerly hands pointer events to the
  /// underlying WebView (useful when nested in scrollable parents).
  static Set<Factory<OneSequenceGestureRecognizer>> createInteractiveGestureRecognizers() {
    return {Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer())};
  }
}
