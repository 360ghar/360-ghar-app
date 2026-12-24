import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ghar360/core/providers/auth_providers.dart';
import 'package:ghar360/core/routes/app_pages.dart';
import 'package:ghar360/core/services/deep_link_service.dart';

final appLinksProvider = Provider<AppLinks>((ref) => AppLinks());
final oauthCallbackProvider = NotifierProvider<OAuthCallbackState, AsyncValue<void>>(
  OAuthCallbackState.new,
);

class OAuthCallbackState extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);
  void update(AsyncValue<void> value) => state = value;
}

final deepLinkServiceProvider = Provider<DeepLinkService>((ref) {
  final links = ref.watch(appLinksProvider);
  final auth = ref.watch(authRepositoryProvider);
  final router = ref.watch(appRouterProvider);
  var tourIntent = 0;
  final service = DeepLinkService(
    initialLink: links.getInitialLink,
    links: links.uriLinkStream,
    completeOAuth: auth.completeOAuthFromUri,
    navigate: (path) {
      if (Uri.parse(path).queryParameters['tour'] == '1') {
        // Each verified OS link is a new intent, including a repeated link
        // after Back. Keep this sequence out of the shareable URL.
        router.go(path, extra: ++tourIntent);
      } else if (router.state.uri.toString() != path) {
        router.go(path);
      }
    },
    oauthState: (state) {
      if (ref.mounted) ref.read(oauthCallbackProvider.notifier).update(state);
    },
  );
  if (!kIsWeb) unawaited(service.start());
  ref.onDispose(service.close);
  return service;
});
