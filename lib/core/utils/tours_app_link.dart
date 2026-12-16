import 'package:flutter/foundation.dart';

import 'package:ghar360/core/utils/tour_url.dart';

/// A store that distributes the 360 Tours app.
enum ToursStore { appStore, playStore }

/// One store button: the store and its validated https page.
@immutable
class ToursStoreLink {
  const ToursStoreLink(this.store, this.uri);

  final ToursStore store;
  final Uri uri;

  @override
  bool operator ==(Object other) =>
      other is ToursStoreLink && other.store == store && other.uri == uri;

  @override
  int get hashCode => Object.hash(store, uri);

  @override
  String toString() => 'ToursStoreLink($store, $uri)';
}

/// Pure builders for the links that open the 360 Tours app.
///
/// The "Create 360 tour" link is a universal link on the fixed host
/// [linkHost]. It does not use `API_BASE_URL`, because only the associated
/// domain opens the installed app. Tests and local runs set `API_BASE_URL` to
/// other hosts.
abstract final class ToursAppLink {
  /// Associated domain of the create link.
  static const String linkHost = 'api.360ghar.com';

  /// Path segment for a tour that has no property yet.
  static const String newPropertySegment = 'new';

  /// Returns `https://api.360ghar.com/tours/create/{id}`.
  ///
  /// The id is [newPropertySegment] when [propertyId] is null or not positive.
  static Uri createTourUri({int? propertyId}) {
    final id = propertyId != null && propertyId > 0 ? '$propertyId' : newPropertySegment;
    return Uri(scheme: 'https', host: linkHost, pathSegments: ['tours', 'create', id]);
  }

  /// Returns the configured store page as an https [Uri].
  ///
  /// Returns null when [configured] is null, empty, not an https URL, has no
  /// host, or holds user credentials.
  static Uri? storeUri(String? configured) {
    final validated = TourUrl.validate(configured);
    if (validated == null) return null;
    final uri = Uri.tryParse(validated);
    if (uri == null || !uri.isScheme('https')) return null;
    return uri;
  }

  /// Returns the store buttons to show, App Store first.
  ///
  /// Web shows each configured store. iOS shows the App Store only. Android
  /// shows Google Play only. Other platforms show each configured store. A
  /// store whose value is empty or unsafe ([storeUri]) is left out.
  static List<ToursStoreLink> storeLinksFor({
    required TargetPlatform platform,
    required bool isWeb,
    required String appStoreUrl,
    required String playStoreUrl,
  }) {
    final bool showAppStore;
    final bool showPlayStore;
    if (isWeb) {
      showAppStore = true;
      showPlayStore = true;
    } else {
      showAppStore = platform != TargetPlatform.android;
      showPlayStore = platform != TargetPlatform.iOS;
    }

    final appStoreUri = showAppStore ? storeUri(appStoreUrl) : null;
    final playStoreUri = showPlayStore ? storeUri(playStoreUrl) : null;
    return List<ToursStoreLink>.unmodifiable([
      if (appStoreUri != null) ToursStoreLink(ToursStore.appStore, appStoreUri),
      if (playStoreUri != null) ToursStoreLink(ToursStore.playStore, playStoreUri),
    ]);
  }
}
