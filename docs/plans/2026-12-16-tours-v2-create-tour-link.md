# Tours v2 in the 360Ghar app: tours host playback and "Create 360 tour" link

Status: active. Phase P0 of 360 Tours v2. Lane: `360-ghar-app`.
Branch: `refactor/untangle-2026-12-15` (work in place; no new branch).

## Purpose

This plan does two things in the 360Ghar app:

1. A property's `virtual_tour_url` of the form
   `https://tours.360ghar.com/embed/{tourId}` or
   `https://tours.360ghar.com/view/{tourId}` plays in the in-app tour WebView
   on the same path as Kuula tours today (design WS3, "360ghar.com and the
   360Ghar app").
2. The owner of a property sees a "Create 360 tour" card on that property's
   details screen. The card opens the fixed deep link
   `https://api.360ghar.com/tours/create/{propertyId}`. The OS opens the
   360 Tours app when it is installed, else the browser. Optional store
   buttons come from configuration and are hidden when the value is empty
   (design WS7 step 4, "Entry points").

Sources: `360-tours/docs/design/2026-12-15-tours-v2-design.md` (WS3, WS7),
the shared brief "Fixed contracts", and this repository's `AGENTS.md`.

## Context

### Current state (read on 2026-12-16)

- `lib/core/utils/tour_url.dart`: `TourUrl.embedHostAllowlist` is
  `{'kuula.co', 'cdn.kuula.co'}`. `TourUrl.isAllowedEmbedHost(url)` matches a
  host exactly or as a subdomain (`host.endsWith('.$allowed')`).
  `TourUrl.isAllowedNavigation(url, allowedOriginUrl:)` allows `about:` bootstrap
  URLs, allowlisted hosts, and the same origin as the first URL.
- `lib/core/widgets/common/tour_webview.dart` (`TourWebView._initialize`):
  `useEmbed = TourUrl.isKuula(validated) || TourUrl.isAllowedEmbedHost(validated)`.
  - `useEmbed == true`: `loadHtmlString(TourUrl.buildIframeEmbedHtml(...))`,
    an iframe shell with `allow="xr-spatial-tracking; gyroscope; accelerometer"`,
    a JS-channel ready probe, an iframe load signal and a 5 s handshake
    deadline.
  - `useEmbed == false`: `loadRequest(Uri.parse(validated))`.
  - Today a tours URL is not on the allowlist, so it takes the `loadRequest`
    path. Adding the host moves it to the iframe shell. This is intentional
    (see Decision Log D2).
- `360-tours/web` serves `/embed/:id` and `/view/:id` as SPA routes
  (`web/wrangler.jsonc`). `web/public/_headers` sends no `X-Frame-Options` and
  no `frame-ancestors`. `web/src/pages/EmbedTourPage.tsx` has no referrer or
  parent-origin gate: it posts to the parent with the parent origin or `*`.
  The backend public tour routes do not gate on `Referer`. So the iframe shell,
  which has a null-origin parent, can load the tours embed.
- The app has **no owner listing screen**. No code calls `GET /properties/me`.
  The only place where the app shows one specific property to its owner is
  `PropertyDetailsView` (`lib/features/property_details/presentation/views/property_details_view.dart`,
  890 lines). The section list is built in
  `_PropertyContentViewState._buildDetailSections`. `PropertyMediaHub` is
  inside `if (property.hasAnyMedia)`.
- Ownership data: `PropertyModel.ownerId` (`int?`, wire key `owner_id`, always
  sent) and `AuthState.user?.id` (`int`, `UserModel.id`) from `authProvider`
  (`lib/core/controllers/auth_controller.dart`). `StorageScope.accountId` is the
  Supabase UUID, not the backend id, so it cannot prove ownership.
- `authProvider` builds `AuthController`, which watches
  `authRepositoryProvider` -> `supabaseClientProvider` ->
  `Supabase.instance.client`. Tests that render `PropertyDetailsView` do not
  override `authProvider` today. A new `ref.watch` of auth state in the details
  build fails in those tests unless they get an override (Task 4 lists them).
- Configuration: `AppConfig` (`lib/core/config/app_config.dart`) reads each key
  through `read(key)`: test overrides, then `_fromEnvironment(key)` (a switch of
  `const String.fromEnvironment('<KEY>')` per key), then the debug map
  `kDevEnv`, then the default. A key that is not in the `_fromEnvironment`
  switch is ignored in real builds. Keys are also listed in
  `.env.production.example`, `.env.development.example` and `netlify-build.sh`.
- URL launch pattern: `launchUrl(uri, mode: LaunchMode.externalApplication)`,
  and `AppToast.error(l10n.text('error'), l10n.text('unable_to_open_link'))`
  when it returns false or throws (`property_media_hub.dart`). Tests mock the
  `plugins.flutter.io/url_launcher` method channel
  (`test/features/property_details/presentation/widgets/property_media_hub_test.dart`).
- The 360Ghar iOS app claims `applinks:360ghar.com` and `www.360ghar.com`
  only. It does not claim `api.360ghar.com`, so the create link cannot route
  back into this app. The backend registry gives the flagship app `/p/*` and
  `/property/*` only.
- Baseline on 2026-12-16 with Flutter 3.44.6:
  `flutter analyze` -> "No issues found!". The full test suite was not run by
  the planner.

### Fixed contracts (from the shared brief; do not change)

- Create link: `https://api.360ghar.com/tours/create/{propertyId}`. Use `new`
  as the id when there is no property. Custom-scheme fallback
  `tours360://create/{propertyId}` is handled by the backend fallback page, not
  by this app.
- Store page URLs are configuration values, empty by default. Hide a store
  button when its value is empty.
- Embed URL that the backend fills into `virtual_tour_url`:
  `https://tours.360ghar.com/embed/{tourId}`.

### Terms

- Tours host: `tours.360ghar.com`.
- Owner: a signed-in user whose backend id equals `property.ownerId`.

## Plan of work

### Interfaces and data shapes

Produced by this lane (exact names):

```dart
// lib/core/utils/tour_url.dart
class TourUrl {
  static const String toursHost = 'tours.360ghar.com';
  // embedHostAllowlist gains toursHost:
  static const Set<String> embedHostAllowlist = {'kuula.co', 'cdn.kuula.co', toursHost};
  // No new matcher: isAllowedEmbedHost already matches the host and its subdomains.
}

// lib/core/config/app_config.dart (new fields, empty by default)
final String toursAppStoreUrl;   // key TOURS_APP_STORE_URL
final String toursPlayStoreUrl;  // key TOURS_PLAY_STORE_URL

// lib/core/utils/tours_app_link.dart (new, pure)
abstract final class ToursAppLink {
  static const String linkHost = 'api.360ghar.com';
  static const String newPropertySegment = 'new';
  /// https://api.360ghar.com/tours/create/{id}; `new` when propertyId is null or not positive.
  static Uri createTourUri({int? propertyId});
  /// The configured store page as an https Uri, or null when empty or unsafe.
  static Uri? storeUri(String? configured);
  /// Store buttons to show: iOS -> App Store only; Android -> Google Play only;
  /// any other platform (web, desktop) -> each configured store. Empty values are left out.
  static List<ToursStoreLink> storeLinksFor({
    required TargetPlatform platform,
    required bool isWeb,
    required String appStoreUrl,
    required String playStoreUrl,
  });
}
enum ToursStore { appStore, playStore }
@immutable
class ToursStoreLink {
  const ToursStoreLink(this.store, this.uri);
  final ToursStore store;
  final Uri uri;
}

// lib/core/controllers/auth_controller.dart (next to authProvider)
/// Backend id of the signed-in user; null for a guest or while no profile is loaded.
final signedInUserIdProvider = Provider<int?>(
  (ref) => ref.watch(authProvider.select((s) => s.isAuthenticated ? s.user?.id : null)),
);

// lib/core/data/models/property_model.dart (pure method, no JSON change)
bool isOwnedBy(int? userId) => userId != null && ownerId != null && ownerId == userId;

// lib/features/property_details/presentation/widgets/create_tour_card.dart (new)
class CreateTourCard extends StatelessWidget {
  const CreateTourCard({super.key, required this.propertyId});
  final int propertyId;
}
```

Consumed (not changed): `PropertyModel.ownerId`, `AuthState.user?.id`,
`AppConfig.instance`, `launchUrl` from `url_launcher`, `AppToast.error`,
`context.l10n.text`, `context.design`, `AppSpacing`, `TourWebView`.

New localized keys (English and Hindi maps in
`lib/core/translations/app_messages.dart`, same keys in both):

| Key | English text |
| --- | --- |
| `create_tour_title` | Create a 360 tour |
| `create_tour_body` | Capture this home with the 360 Tours app. When you publish the tour, it shows on this listing. |
| `create_tour_action` | Create 360 tour |
| `create_tour_app_store` | Get 360 Tours on the App Store |
| `create_tour_play_store` | Get 360 Tours on Google Play |

The failure toast reuses `error` and `unable_to_open_link`.

### Behavior

- **Playback.** A `virtual_tour_url` on `tours.360ghar.com` (any path, for
  example `/embed/{id}` or `/view/{id}`) loads through the iframe shell, the
  same path as Kuula. Navigation to the tours host is allowed. Lookalike hosts
  (`tours.360ghar.com.evil.com`, `evil-tours.360ghar.com`) and the bare
  `360ghar.com` are not on the allowlist. The app does not rewrite `/view/` to
  `/embed/`.
- **Who sees the card.** Only when `property.isOwnedBy(ref.watch(signedInUserIdProvider))`
  is true. Guests, other users, and a session that has no loaded profile see
  nothing, and the layout does not change for them (no extra gap).
- **Where.** In `_buildDetailSections`, directly after the media block and
  outside `if (property.hasAnyMedia)`, so an owner with no media still sees it.
  The view adds `[CreateTourCard(propertyId: property.id), gap]` only when the
  user is the owner. Embedded detail panes (Explore, Saved, Visits) show it too.
- **Tap "Create 360 tour".** `launchUrl(ToursAppLink.createTourUri(propertyId: id),
  mode: LaunchMode.externalApplication)`. A false result or an exception shows
  `AppToast.error(l10n.text('error'), l10n.text('unable_to_open_link'))`. Log
  only the failure category (`DebugLogger.warning('Create tour link failed: ${e.runtimeType}')`),
  never the URL. No `canLaunchUrl` probe and no custom-scheme launch.
- **Store buttons.** One `OutlinedButton` per entry of
  `ToursAppLink.storeLinksFor(...)` with `AppConfig.instance.toursAppStoreUrl`
  and `toursPlayStoreUrl`. With the default empty values, no store button
  shows. A store tap uses the same launch and failure handling.
- **Accessibility.** Buttons have visible text labels. The card root has
  `Semantics(identifier: 'qa.property_details.create_tour')`. It fits 320 px
  width, 2x text, Hindi, and both themes.

### Tasks (in order)

Each task: format only the files you changed (`dart format <paths>`), run the
gates, and commit only your paths with
`git commit -m "<msg>" -- <paths>` (for a new file, `git add -- <path>` first).
Check `git config user.email` prints `saksham1991999@gmail.com` before each
commit.

1. **T1: Tours host on the tour allowlist.** `lib/core/utils/tour_url.dart`,
   `test/core/utils/tour_url_test.dart`,
   `test/core/widgets/common/tour_webview_test.dart`.
2. **T2: Store-link configuration and the pure create-link builder.**
   `lib/core/config/app_config.dart`, `lib/core/utils/tours_app_link.dart`
   (new), `.env.production.example`, `.env.development.example`,
   `netlify-build.sh`, `test/core/config/app_config_test.dart`,
   `test/core/utils/tours_app_link_test.dart` (new).
3. **T3: Owner identity and the `CreateTourCard` widget.**
   `lib/core/controllers/auth_controller.dart`,
   `lib/core/data/models/property_model.dart`,
   `lib/features/property_details/presentation/widgets/create_tour_card.dart`
   (new), `lib/core/translations/app_messages.dart`, tests (new):
   `test/features/property_details/presentation/widgets/create_tour_card_test.dart`,
   `test/core/data/models/property_model_owner_test.dart`,
   `test/core/controllers/signed_in_user_id_provider_test.dart`.
4. **T4: Show the card on the owner's property details.**
   `lib/features/property_details/presentation/views/property_details_view.dart`,
   `test/features/property_details/presentation/views/property_details_view_test.dart`,
   and a `signedInUserIdProvider` override in each harness that renders
   `PropertyDetailsView`:
   - `test/helpers/provider_test_app.dart`: `pumpProviderApp` adds
     `signedInUserIdProvider.overrideWithValue(null)` by default, in the same
     pattern as the image cache default. It skips the default when the caller
     overrides `signedInUserIdProvider` or `authProvider`. This covers
     `property_details_view_test.dart` and `visits_view_test.dart`.
   - `test/helpers/property_screen_harness.dart` (Saved two-pane).
   - `test/helpers/explore_test_harness.dart` (Explore detail pane).
   - `test/visual/property_details_golden_test.dart`.
   - Any other test that fails in the full run with an uninitialized Supabase
     assertion (for example two-pane goldens or router tests): add the same
     override to its harness.
5. **T5: Lane docs and full lane gates.** `docs/api-contract.md`,
   `AGENTS.md` (environment keys line only), `docs/migration/property-details-tour.md`,
   `docs/feature_tracker.csv`, this plan.

## Validation

Run from `360-ghar-app/`. Flutter binary:
`/Users/sakshammittal/fvm/versions/3.44.6/bin/flutter` (written `flutter` below).

- Per task: `flutter analyze`, then `flutter test <the task's test files>`.
- T4: `flutter test` (full suite), because harness changes affect many tests.
  Also `flutter test test/visual/property_details_golden_test.dart`: the golden
  images must not change (non-owner layout is unchanged). Do not pass
  `--update-goldens`.
- T5 (full lane gates): `flutter analyze && flutter test --coverage`
  (a superset of `flutter test`). Then compute line coverage from
  `coverage/lcov.info` (sum of `LH:` / sum of `LF:`, the same rule as
  `.github/workflows/lint.yaml`) and record it. The CI gate is 85 %.
  `coverage/` is gitignored; do not commit it.

Acceptance:

- `TourUrl.isAllowedEmbedHost('https://tours.360ghar.com/embed/abc')` and
  `.../view/abc` are true. `TourWebView` with either URL calls
  `loadHtmlString` once and `loadRequest` zero times, and the shell HTML holds
  the escaped tour URL.
- `ToursAppLink.createTourUri(propertyId: 100).toString()` is
  `https://api.360ghar.com/tours/create/100`; with `null`, `0` or `-1` it ends
  in `/tours/create/new`.
- On property details, the owner sees "Create 360 tour"; a tap sends
  `https://api.360ghar.com/tours/create/{id}` to the url_launcher channel. A
  guest and another user do not see the card.
- With empty store config, no store button. With a configured https value on
  the current platform, the matching button shows and opens that URL.

### NOT-RUN (cannot run in this lane)

- The universal link opens the installed 360 Tours app on a real iPhone or
  Android phone. Reason: the tours app is not in the stores, its new bundle ID
  is not decided (WS7 step 1), and the backend tours-app registry entry and
  association files are not served yet. No device builds in this lane.
- The browser fallback page at `https://api.360ghar.com/tours/create/{id}`
  when the app is not installed. Reason: backend lane work; not deployed.
- A real `tours.360ghar.com` tour plays in a native WKWebView or Android
  WebView (iframe shell, gyroscope, network). Reason: no iOS or Android builds
  in this lane; widget tests use the fake WebView platform. Manual check on
  the "iPhone 18 Pro" simulator stays for a later device step.
- Store buttons against real store pages. Reason: the store URLs are empty
  until the 360 Tours app is released (WS7).

### Cross-lane dependencies

- Backend: serve `https://api.360ghar.com/tours/create/*` (fallback page) and
  the tours-app entries in `apple-app-site-association` and `assetlinks.json`
  (registry entry with `path_prefix="tours"`). Without them the link opens a
  browser page only.
- Tours web: keep `/embed/*` and `/view/*` frameable, with no
  `X-Frame-Options`, no `frame-ancestors` and no parent-origin gate. D2 loads
  them from an iframe shell whose parent origin is null.

## Progress

- [x] 2026-12-16 Planner: read design WS3/WS7, brief, `AGENTS.md`, and the code
  named above. Baseline `flutter analyze`: no issues.
- [ ] T1 Tours host on the tour allowlist.
- [ ] T2 Store-link configuration and the create-link builder.
- [ ] T3 Owner identity and `CreateTourCard`.
- [ ] T4 Card on the owner's property details.
- [ ] T5 Lane docs and full lane gates.

## Decision Log

- **D1. Entry point is the property details screen, not a new "My listings"
  screen.** The app has no owner listing flow and does not call
  `GET /properties/me`. The details screen is the one place where the app
  shows a specific property to its owner. A "My listings" screen is a
  follow-up proposal, not part of this plan.
- **D2. Add `tours.360ghar.com` to `embedHostAllowlist` and accept the
  change from `loadRequest` to the iframe shell.** The tours `/embed/:id`
  page is built to run in an iframe, the shell grants gyroscope and
  accelerometer, and the shell's load handshake detects a dead tour. The tours
  web app has no frame or referrer gate (checked `_headers`,
  `EmbedTourPage.tsx`, backend `public.py`). Add exactly `tours.360ghar.com`,
  never `360ghar.com`.
- **D3. No `/view/` to `/embed/` rewrite.** Both paths play. The backend
  fills `/embed/` URLs. A rewrite would change what an owner stored and adds a
  rule without a real need.
- **D4. Build the create link from the literal host `api.360ghar.com`, not
  from `API_BASE_URL`.** The universal link works only on the associated
  domain. Tests and local runs set `API_BASE_URL` to other hosts.
- **D5. Launch the https link only, with `LaunchMode.externalApplication`.**
  Probing `tours360://` with `canLaunchUrl` needs new `LSApplicationQueriesSchemes`
  and Android `<queries>` entries that this lane cannot build-check. The
  backend fallback page tries the custom scheme.
- **D6. Store URLs are `AppConfig` keys `TOURS_APP_STORE_URL` and
  `TOURS_PLAY_STORE_URL`, empty by default.** Each key is added to the
  `_fromEnvironment` switch, the two `.env.*.example` files and
  `netlify-build.sh`, so a real build can set them. A value that is not a
  safe https URL counts as empty.
- **D7. Ownership from a narrow `signedInUserIdProvider`.** Widgets watch one
  `int?`, not the whole auth state. Tests that render property details
  override this provider (or `authProvider`) instead of building the real
  Supabase-backed controller.
- **D8. Store buttons per platform.** iOS shows the App Store button only,
  Android the Google Play button only, web and desktop each configured store.
- **D9. No backend, OpenAPI or JSON model changes.** `owner_id` is already
  parsed. No `build_runner` run is needed.

## Notes for the 360-tours root docs (returned by the lane, not written here)

- `FEATURES_AND_USER_FLOWS.md`: the 360Ghar app plays `tours.360ghar.com`
  tours from `virtual_tour_url` and shows the property owner a
  "Create 360 tour" card that opens `https://api.360ghar.com/tours/create/{propertyId}`.
- `VERIFICATION_LOG.md`: list the NOT-RUN items above.
