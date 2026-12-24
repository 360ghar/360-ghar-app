# Tours v2 in the 360Ghar app: tours host playback and "Create 360 tour" link

Status: active. Phase P0 of 360 Tours v2. Lane: `360-ghar-app`.
Branch: `refactor/untangle-2026-12-15` (work in place; no new branch).

## Purpose

This plan does two things in the 360Ghar app:

1. A property's `virtual_tour_url` of the form
   `https://tours.360ghar.com/embed/{tourId}` or
   `https://tours.360ghar.com/view/{tourId}` plays in the in-app tour WebView
   (design WS3, "360ghar.com and the 360Ghar app"). Since D17 it loads as the
   top-level document, not in the Kuula iframe shell.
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
    (see Decision Log D2). D17 supersedes D2: the tours host stays on the
    allowlist, but it keeps the `loadRequest` path.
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
- `_buildDetailSections` does not run inside `_PropertyContentViewState.build()`.
  It runs inside the `Builder` and `LayoutBuilder` callbacks of
  `_buildSingleColumnBody` and `_buildTwoPaneBody`. In flutter_riverpod 3.4.3,
  `ConsumerStatefulElement.build()` closes all old dependencies at its end. A
  `ref.watch` in a layout callback makes a new subscription after each build,
  and the next build closes it. The same file already uses a `Consumer` for
  this reason (`_buildFavouriteButton`). The card slot uses a `Consumer` too
  (D7).
- Ownership data: `PropertyModel.ownerId` (`int?`, wire key `owner_id`, always
  sent) and `AuthState.user?.id` (`int`, `UserModel.id`) from `authProvider`
  (`lib/core/controllers/auth_controller.dart`). `StorageScope.accountId` is the
  Supabase UUID, not the backend id, so it cannot prove ownership.
- `authProvider` builds `AuthController`, which watches
  `authRepositoryProvider` -> `supabaseClientProvider` ->
  `Supabase.instance.client`. Tests that render `PropertyDetailsView` do not
  override `authProvider` today. A new `ref.watch` of auth state in the details
  view fails in those tests unless they get an override (Task 4 lists them).
- Configuration: `AppConfig` (`lib/core/config/app_config.dart`) reads each key
  through `read(key)`: test overrides, then `_fromEnvironment(key)` (a switch of
  `const String.fromEnvironment('<KEY>')` per key), then the debug map
  `kDevEnv`, then the default. A key that is not in the `_fromEnvironment`
  switch is ignored in real builds. Keys are also listed in
  `.env.production.example` and `.env.development.example`.
- Release builds get their dart-defines from `dart_defines.json`. Five scripts
  write that file from a fixed key list (a Python `payload` dict), each with
  its own `env:` mapping:
  - `netlify-build.sh` (web build).
  - `.github/workflows/build.yml`, step "Create dart-define config": one
    payload for the Android APK build and the Shorebird Android release.
  - `.github/workflows/release-ios.yml`, step "Create dart-define config": the
    iOS Shorebird release. It also has a `required` list.
  - `.github/workflows/maestro-e2e.yml`: two payloads, one in the Android job
    and one in the iOS job.
  A key that is not in a payload is not set in that build. `tool/env_to_dart_defines.dart`
  and `tool/sync_dev_env.dart` copy all keys of an env file, so they need no
  change.
- URL launch pattern: `launchUrl(uri, mode: LaunchMode.externalApplication)`,
  and `AppToast.error(l10n.text('error'), l10n.text('unable_to_open_link'))`
  when it returns false or throws. `PropertyMediaHub` is a `StatelessWidget`;
  its `_openStreetView` checks `context.mounted` after the await
  (`property_media_hub.dart`). Tests mock the
  `plugins.flutter.io/url_launcher` method channel
  (`test/features/property_details/presentation/widgets/property_media_hub_test.dart`).
- The 360Ghar iOS app claims `applinks:360ghar.com` and `www.360ghar.com`
  only. It does not claim `api.360ghar.com`, so the create link cannot route
  back into this app. The backend registry gives the flagship app `/p/*` and
  `/property/*` only.
- Baseline before this plan's work (2026-12-16, Flutter 3.44.6):
  `flutter analyze` -> "No issues found!". The planner did not run the full
  test suite. Design step E0 requires a baseline run before the first change,
  so T1 starts with one full `flutter test` on the unchanged tree and records
  the result in "Test baseline" below.
- `test/visual/failures/` holds 8 tracked PNG files
  (`discover_out_of_area_light_390_en_1x_*` and
  `discover_out_of_area_light_466x678_duo_outer_*`). A golden test that fails
  writes its diff images into this folder, so a test run can change tracked
  files or add untracked files there. These files are never part of a lane
  commit (D10).
- `actionlint` (`/opt/homebrew/bin/actionlint`) on `build.yml`,
  `release-ios.yml` and `maestro-e2e.yml` reports 12 findings today (shellcheck
  `info`/`warning` items and one `github.head_ref` note), and exits 1. These are
  not in the lines that T2 changes.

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
- Baseline record: the "Test baseline" section of this plan, written by T1.
- Pre-existing failure: a test that is in the baseline record's failure list.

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
  // Added by D17 (fix F1). TourWebView uses usesIframeShell to choose the path.
  static bool isToursHost(String url);
  static bool usesIframeShell(String url); // isAllowedEmbedHost && !isToursHost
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
  example `/embed/{id}` or `/view/{id}`) loads as the top-level document
  (`loadRequest`, D17), so the pause script reaches its `<audio>` and
  `<video>`. Kuula keeps the iframe shell. Navigation to the tours host is
  allowed. Lookalike hosts
  (`tours.360ghar.com.evil.com`, `evil-tours.360ghar.com`) and the bare
  `360ghar.com` are not on the allowlist. The app does not rewrite `/view/` to
  `/embed/`.
- **Who sees the card.** A `Consumer` in the card slot computes
  `property.isOwnedBy(ref.watch(signedInUserIdProvider))`. The card shows
  only when this is true. Guests, other users, and a session that has no
  loaded profile see nothing: the `Consumer` returns `const SizedBox.shrink()`,
  which has zero size, so the layout and the golden images do not change for
  them (no extra gap). A sign-out while the screen is open removes the card.
- **Where.** In `_buildDetailSections`, directly after the media block and
  outside `if (property.hasAnyMedia)`, so an owner with no media still sees it.
  The slot is one `Consumer` child of the section `Column`. For the owner it
  returns `Column(crossAxisAlignment: CrossAxisAlignment.stretch, children:
  [CreateTourCard(propertyId: property.id), gap])`. The `gap` is inside the
  `Consumer`, so a non-owner gets no gap. Embedded detail panes (Explore,
  Saved, Visits) show it too.
- **Tap "Create 360 tour".** `launchUrl(ToursAppLink.createTourUri(propertyId: id),
  mode: LaunchMode.externalApplication)`. A false result or an exception shows
  `AppToast.error(l10n.text('error'), l10n.text('unable_to_open_link'))`.
  `CreateTourCard` is a `StatelessWidget`, so it checks `context.mounted`
  after each `await` and before it uses `context` (the `_openStreetView`
  pattern). Log only the failure category
  (`DebugLogger.warning('Create tour link failed: ${e.runtimeType}')`), never
  the URL. No `canLaunchUrl` probe and no custom-scheme launch.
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
Before each commit, check that `git config user.email` prints the commit
identity that the workspace guide (`../AGENTS.md`) gives for this repo. After each test run, do the failures-folder check in "Validation".

1. **T1: Test baseline, then the tours host on the tour allowlist.**
   - First, before any change: one full `flutter test` on the unchanged tree
     with the JSON file reporter ("Validation", "Full-suite runs"). Write the
     result into "Test baseline" in this plan. Commit only this plan
     (`docs(plans): record the test baseline for the tours v2 app lane`).
   - Then: `lib/core/utils/tour_url.dart`, `test/core/utils/tour_url_test.dart`,
     `test/core/widgets/common/tour_webview_test.dart` (and the
     `tour_webview.dart` class doc comment, if it says Kuula only).
2. **T2: Store-link configuration and the pure create-link builder.**
   `lib/core/config/app_config.dart`, `lib/core/utils/tours_app_link.dart`
   (new), `.env.production.example`, `.env.development.example`,
   `netlify-build.sh`, `.github/workflows/build.yml`,
   `.github/workflows/release-ios.yml`, `.github/workflows/maestro-e2e.yml`,
   `test/core/config/app_config_test.dart`,
   `test/core/utils/tours_app_link_test.dart` (new).
   In each of the five payloads (netlify, build, release-ios, two in
   maestro-e2e), add `"TOURS_APP_STORE_URL": env("TOURS_APP_STORE_URL")` and
   `"TOURS_PLAY_STORE_URL": env("TOURS_PLAY_STORE_URL")` (empty default). In
   each workflow step `env:` block that feeds a payload, add
   `TOURS_APP_STORE_URL: ${{ secrets.TOURS_APP_STORE_URL }}` and
   `TOURS_PLAY_STORE_URL: ${{ secrets.TOURS_PLAY_STORE_URL }}`, the same
   mapping as the other keys. Do not add them to the `required` list in
   `release-ios.yml` or to the Maestro `secrets-check` job.
3. **T3: Owner identity and the `CreateTourCard` widget.**
   `lib/core/controllers/auth_controller.dart`,
   `lib/core/data/models/property_model.dart`,
   `lib/features/property_details/presentation/widgets/create_tour_card.dart`
   (new), `lib/core/translations/app_messages.dart`, tests (new):
   `test/features/property_details/presentation/widgets/create_tour_card_test.dart`,
   `test/core/data/models/property_model_owner_test.dart`,
   `test/core/controllers/signed_in_user_id_provider_test.dart`.
4. **T4: Show the card on the owner's property details.**
   `lib/features/property_details/presentation/views/property_details_view.dart`
   (the `Consumer` slot from "Behavior"),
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
     assertion and is not in the baseline record (for example two-pane
     goldens or router tests): add the same override to its harness.
5. **T5: Lane docs and full lane gates.** `docs/api-contract.md`,
   `AGENTS.md` (environment keys line only), `docs/migration/property-details-tour.md`,
   `docs/feature_tracker.csv` (row PD-008, text in "Validation"), this plan
   (Progress and Outcomes).

## Validation

Run from `360-ghar-app/`. Flutter binary: the Flutter 3.44.6 `flutter` on
`PATH` (for example the fvm copy of 3.44.6), written `flutter` or `$F` below.
Scratchpad: a folder outside the repo, written `$R` for its root and `$S` for
`$R/lanes/ghar-app`. The files that T1 to T3 wrote in the old scratchpad are
copied to `$R/old-scratchpad/`.

### Gate rule

A test gate passes when the run has no failure outside the baseline record.
Report each pre-existing failure that the run shows as "pre-existing". Do not
fix, skip or hide a pre-existing failure. Report a new failure with its
output, and fix it before the commit. `flutter analyze` must print
"No issues found!".

### Full-suite runs (T1 baseline, T4, T5)

Use the JSON file reporter so that the failing test names are on record. The
run has 243 test files and can take more than 10 minutes. Run it as a
background command, or give it the 600000 ms timeout and move to a background
run if it stops at that limit. The command exits non-zero when any test
fails; this is expected when the baseline has failures.

```sh
F=flutter                 # Flutter 3.44.6 on PATH
R=<scratchpad root>       # a folder outside the repo
S="$R/lanes/ghar-app"
$F test --file-reporter "json:$S/ghar-app-<run>.json"            # T1 baseline, T4
$F test --coverage --file-reporter "json:$S/ghar-app-<run>.json" # T5
```

Summarize a run (counts, then one `FAIL <file> :: <test name>` line per
failure):

```sh
python3 - "$S/ghar-app-<run>.json" <<'EOF'
import json, sys
tests, suites, done = {}, {}, []
for line in open(sys.argv[1]):
    line = line.strip()
    if not line.startswith("{"):
        continue
    e = json.loads(line)
    t = e.get("type")
    if t == "suite":
        suites[e["suite"]["id"]] = e["suite"].get("path")
    elif t == "testStart":
        tests[e["test"]["id"]] = e["test"]
    elif t == "testDone":
        done.append(e)
failed = [d for d in done if d["result"] != "success"]
passed = [d for d in done if d["result"] == "success" and not d["hidden"] and not d["skipped"]]
skipped = [d for d in done if d["skipped"]]
print(f"passed={len(passed)} failed={len(failed)} skipped={len(skipped)}")
for d in failed:
    t = tests[d["testID"]]
    print(f"FAIL {suites.get(t['suiteID'])} :: {t['name']}")
EOF
```

Compare the `FAIL` lines of a T4 or T5 run with the baseline record. A `FAIL`
line that is in the record is pre-existing. Any other `FAIL` line is new.

### Failures-folder check (after every test run)

Run `git status --short -- test/visual/failures/`.

- A tracked PNG shows as modified (` M`): the run rewrote it. This is an
  abandoned change. Restore only that folder's tracked files with
  `git restore --source=HEAD --worktree -- test/visual/failures/`, and report
  "golden failure images rewritten by <run>; restored".
- A new PNG shows as untracked (`??`): do not delete it (deletion needs user
  approval) and never stage it. List it in the task report.
- Never stage or commit any path under `test/visual/failures/`.

### Per-task gates

- T1: `flutter analyze`; `flutter test test/core/utils/tour_url_test.dart
  test/core/widgets/common/tour_webview_test.dart test/core/routes
  test/features/tour test/features/discover
  test/features/property_details/presentation/widgets/property_media_hub_test.dart`.
- T2: `flutter analyze`; `flutter test test/core/config/app_config_test.dart
  test/core/utils/tours_app_link_test.dart`; `bash -n netlify-build.sh`; the
  "T2 payload check" below; and `actionlint .github/workflows/build.yml
  .github/workflows/release-ios.yml .github/workflows/maestro-e2e.yml 2>&1 |
  grep -cE '^\.github/workflows/[^:]+:[0-9]+:[0-9]+: '` prints `12` (the
  baseline count; actionlint exits 1 before and after T2, so do not write
  "actionlint passes").
- T3: `flutter analyze`; `flutter test` on the three new test files,
  `test/core/translations` and `test/core/controllers/auth_controller_test.dart`.
- T4: `flutter analyze`; `flutter test test/features/property_details
  test/features/likes test/features/explore test/features/visits
  test/visual/property_details_golden_test.dart`. The golden tests give the
  same result as in the baseline record (the non-owner layout is unchanged).
  Never pass `--update-goldens`.
  Then the full suite ("Full-suite runs"), compared with the baseline record.
- T5 (full lane gates): `flutter analyze`, then
  `flutter test --coverage --file-reporter ...` (a superset of `flutter test`),
  compared with the baseline record. Compute line coverage from
  `coverage/lcov.info` as sum of `LH:` / sum of `LF:` (the rule in
  `.github/workflows/lint.yaml`) and record it. The CI gate is 85 %.
  `coverage/` is gitignored; do not commit it. After the commit,
  `git status --short` shows no lane change. The only allowed lines are
  untracked files under `test/visual/failures/` that a run made; list them.

### T2 payload check

Each of the five Python blocks compiles and holds each new key once. The
script counts each key twice, as the dict key and as the `env(...)` argument
(D13), so expect five lines that end in `2 2`. Run it from `360-ghar-app/` as written (the
closing `EOF` must start in column 1).

```sh
python3 - <<'EOF'
import re, textwrap
for p in [".github/workflows/build.yml", ".github/workflows/release-ios.yml",
          ".github/workflows/maestro-e2e.yml", "netlify-build.sh"]:
    text = open(p).read()
    for block in re.findall(r"<<'PY'\n(.*?)\n[ ]*PY\n", text, re.S):
        src = textwrap.dedent(block)
        compile(src, p, "exec")
        print(p, src.count('"TOURS_APP_STORE_URL"'), src.count('"TOURS_PLAY_STORE_URL"'))
EOF
```

### Feature tracker row (T5)

Append this exact line at the end of `docs/feature_tracker.csv` (the file
ends with a newline; `\n` is a literal backslash and `n`, as in the other
rows):

```csv
PD-008,Property Details,PropertyDetailsView,"As a property owner, I want to start a 360 tour of my listing from its details screen, so that buyers can see the home remotely","- Owner-only Create 360 tour card after the media section\n- Tap opens https://api.360ghar.com/tours/create/{propertyId} outside the app\n- Store buttons show only for configured https store URLs (App Store on iOS, Google Play on Android, both on web)\n- A failed launch shows the Unable to open link toast","- Guest or another user sees no card\n- Signed-in session with no loaded profile\n- Owner with no media\n- Empty or unsafe store URL\n- Sign-out while the screen is open",automated_verified,"Unit and widget tests pass. NOT-RUN: universal link into the 360 Tours app on a device, backend fallback page at /tours/create/{id}, tours.360ghar.com playback in a native WebView, store buttons against real store pages","test/features/property_details/presentation/widgets/create_tour_card_test.dart; test/features/property_details/presentation/views/property_details_view_test.dart; test/core/utils/tours_app_link_test.dart",P1
```

Then check the CSV:

```sh
python3 -c "import csv; r=list(csv.reader(open('docs/feature_tracker.csv', newline=''))); print(len(r), {len(x) for x in r}, r[-1][0], r[-1][6])"
```

Expected output: `104 {10} PD-008 automated_verified`.

### Acceptance

- `TourUrl.isAllowedEmbedHost('https://tours.360ghar.com/embed/abc')` and
  `.../view/abc` are true. `TourWebView` with either URL calls
  `loadRequest` once with that URL and `loadHtmlString` zero times (D17). A
  background or hidden-tab pause sends the media pause script to that same
  top-level document.
- `ToursAppLink.createTourUri(propertyId: 100).toString()` is
  `https://api.360ghar.com/tours/create/100`; with `null`, `0` or `-1` it ends
  in `/tours/create/new`.
- On property details, the owner sees "Create 360 tour"; a tap sends
  `https://api.360ghar.com/tours/create/{id}` to the url_launcher channel. A
  guest and another user do not see the card. A sign-out while the screen is
  open removes the card.
- With empty store config, no store button. With a configured https value on
  the current platform, the matching button shows and opens that URL.
- Every release build script sets `TOURS_APP_STORE_URL` and
  `TOURS_PLAY_STORE_URL` (payload check above).

### NOT-RUN (cannot run in this lane)

- The universal link opens the installed 360 Tours app on a real iPhone or
  Android phone. Reason: the tours app is not in the stores, its new bundle ID
  is not decided (WS7 step 1), and the backend tours-app registry entry and
  association files are not served yet. No device builds in this lane.
- The browser fallback page at `https://api.360ghar.com/tours/create/{id}`
  when the app is not installed. Reason: backend lane work; not deployed.
- A real `tours.360ghar.com` tour plays in a native WKWebView or Android
  WebView (top-level load, gyroscope, network), and the pause script stops
  its hotspot audio and video on a hidden tab and in the background. Reason:
  no iOS or Android builds in this lane; widget tests use the fake WebView
  platform, which has no DOM, so they prove the load path and that the pause
  script is sent, not that media stops. Manual check on the "iPhone 18 Pro"
  simulator stays for a later device step.
- Store buttons against real store pages. Reason: the store URLs are empty
  until the 360 Tours app is released (WS7).
- The GitHub Actions workflows and the Netlify build with the two new keys.
  Reason: this lane cannot push and does not deploy. Only the static checks
  in T2 ran.

### Cross-lane dependencies

- Backend: serve `https://api.360ghar.com/tours/create/*` (fallback page) and
  the tours-app entries in `apple-app-site-association` and `assetlinks.json`
  (registry entry with `path_prefix="tours"`). Without them the link opens a
  browser page only.
- Tours web: keep `/embed/*` and `/view/*` working as a top-level page in a
  WebView (`EmbedTourPage.tsx` posts to its own window when it has no
  parent). To move the app back to the iframe shell (D2), the embed page must
  first accept a `pause` command from its parent (`embedMessages.ts`
  `EmbedInboundCommand`) that pauses all its `<audio>` and `<video>`; keep
  the pages frameable, with no `X-Frame-Options`, no `frame-ancestors` and
  no parent-origin gate.
- Release owner: set the GitHub secrets and Netlify variables
  `TOURS_APP_STORE_URL` and `TOURS_PLAY_STORE_URL` when the 360 Tours app is
  in the stores (WS7). Until then they stay unset and the buttons stay hidden.

## Test baseline

Written by T1 before any code change. T4 and T5 compare against it.

- Date: 2026-12-16. Flutter 3.44.6 (Dart 3.12.2). Tree: commit `0a2df3f`,
  `git status --short` empty before the run.
- Command (from `360-ghar-app/`):

  ```sh
  $F test --file-reporter "json:$R/old-scratchpad/ghar-app-baseline.json"
  ```

  The run wrote the report to the old scratchpad. The path above is its copy.

- Result: exit code 0, "All tests passed!". The JSON report ends with a
  `done` event (`"success":true`) and holds 243 test suites (243 test files
  under `test/`).
- Counts line from the "Full-suite runs" script:

  ```text
  passed=3794 failed=0 skipped=0
  ```

- Failures: No failures. There are no `FAIL` lines. So any `FAIL` line in a
  later run is a new failure.
- Failures-folder check: `git status --short -- test/visual/failures/` printed
  nothing. No tracked PNG was rewritten and no untracked PNG was added. The
  folder still holds only the 8 tracked PNG files.

## Progress

- [x] 2026-12-16 Planner: read design WS3/WS7, brief, `AGENTS.md`, and the code
  named above. Baseline `flutter analyze`: no issues.
- [x] 2026-12-16 Planner revision after review: baseline run moved to the
  start of T1; workflow payloads added to T2; card slot is a `Consumer`;
  `context.mounted` in `CreateTourCard`; tracker status
  `automated_verified`; Progress records T1 to T4 hashes only.
- [x] 2026-12-16 T1 Test baseline, then the tours host on the tour allowlist.
  `0bcc333` (baseline record), `429e371` (tours host on the allowlist).
- [x] 2026-12-16 T2 Store-link configuration and the create-link builder.
  `5a453c0` (feature), `abb681a` (D13).
- [x] 2026-12-16 T3 Owner identity and `CreateTourCard`. `04e04df`
  (feature), `2044e5c` (D14), `20f0cb4` (D14 correction).
- [x] 2026-12-16 T4 Card on the owner's property details. `b850bea`
  (feature), `9d00bc7` (D15).
- [x] 2026-12-16 T5 Lane docs and full lane gates. The gates ran at `9d00bc7`
  (the T5 commit changes docs only). `flutter analyze`: "No issues found!".
  `flutter test --coverage --file-reporter json:$S/ghar-app-t5.json`: exit 0,
  "All tests passed!", `passed=3850 failed=0 skipped=0` in 247 suites, no
  `FAIL` line (baseline: 3794 passed, 0 failed, 243 suites). Line coverage
  92.85 % (18065 of 19456 lines; CI gate 85 %). The failures folder did not
  change. The CSV check printed `104 {10} PD-008 automated_verified`.
- [x] 2026-12-16 Review fix F1 (D17): tours URLs load as the top-level
  document, so the media pause script reaches their hotspot audio and video.
  `flutter analyze`: "No issues found!". `flutter test --file-reporter
  json:$S/ghar-app-f1-fix.json`: exit 0, "All tests passed!",
  `passed=3856 failed=0 skipped=0` in 247 suites, no `FAIL` line (6 new
  tests). The failures folder did not change. The lane report gives the
  commit hash.

T5 ticks T1 to T4 with the date and the commit hashes (from
`git log --format='%h %s' -n 30`, matched on the commit subjects). T1 has
two commits (baseline record, then the feature); record both. T5 ticks
T5 with the gate results that T5 ran itself. The T5 commit hash cannot be in
its own commit; the lane report gives it.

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
  `_fromEnvironment` switch, the two `.env.*.example` files, and every script
  that writes `dart_defines.json`: `netlify-build.sh` (web),
  `.github/workflows/build.yml` (Android APK and Shorebird Android),
  `.github/workflows/release-ios.yml` (iOS Shorebird) and both payloads in
  `.github/workflows/maestro-e2e.yml`. Each workflow maps the keys from
  repository secrets of the same name, like the other keys there. An unset
  secret gives an empty value, so the keys are not in the `required` list. A
  value that is not a safe https URL counts as empty. (Revised after review:
  the first version named only `netlify-build.sh`, so native store builds
  could not set the keys.)
- **D7. Ownership from a narrow `signedInUserIdProvider`, watched in a
  `Consumer`.** Widgets watch one `int?`, not the whole auth state.
  `_buildDetailSections` runs in `Builder` and `LayoutBuilder` callbacks, not
  in `_PropertyContentViewState.build()`, so a `ref.watch` there makes and
  closes a subscription on each build. The card slot is a `Consumer`, as
  `_buildFavouriteButton` in the same file is. Only the slot rebuilds when the
  user id changes. The `Consumer` returns `SizedBox.shrink()` for a
  non-owner, so the non-owner layout is the same as before. Tests that render
  property details override `signedInUserIdProvider` (or `authProvider`)
  instead of building the real Supabase-backed controller.
- **D8. Store buttons per platform.** iOS shows the App Store button only,
  Android the Google Play button only, web and desktop each configured store.
- **D9. No backend, OpenAPI or JSON model changes.** `owner_id` is already
  parsed. No `build_runner` run is needed.
- **D10. Baseline first; earlier failures are reported, not fixed.** Design
  step E0 requires a baseline test run before the first change. T1 runs the
  full suite on the unchanged tree and records it in "Test baseline". Later
  gates fail only on a failure that is not in that record. Golden failure
  images under `test/visual/failures/` are test output, not lane work: a
  rewritten tracked image is restored with
  `git restore --source=HEAD --worktree -- test/visual/failures/` (the
  brief's "revert an abandoned change", limited to that folder), and a new
  untracked image is left in place and reported, because deleting files needs
  user approval.
- **D11. Tracker status `automated_verified`, not `fixed`.** The device,
  universal-link and store checks are NOT-RUN. `automated_verified` is the
  status that the `MIG-00x` rows use for "automated tests pass, native checks
  open". The row's `error_notes` names the NOT-RUN checks.
- **D12. Progress records commit hashes for T1 to T4 only.** A commit cannot
  hold its own hash, and the brief forbids `--amend`. The lane report gives the
  T5 hash.
- **D13. The "T2 payload check" script prints `2 2`, not `1 1` (found in
  T2).** The script counts the text `"TOURS_APP_STORE_URL"` in each block.
  The required payload line `"TOURS_APP_STORE_URL": env("TOURS_APP_STORE_URL"),`
  holds that text twice: once as the dict key and once as the `env()`
  argument. So the script cannot print `1 1` for a correct payload. On the
  unchanged tree it printed `0 0` on five lines. After T2 it prints `2 2` on
  five lines and exits 0 (each block compiles). Two other checks show one key
  per payload: a count of `"TOURS_APP_STORE_URL":` (with the colon) and an
  `ast` parse of each `payload` dict both print `1 1` on five lines, and the
  `env()` argument is the same key. The payload text stays as specified. When
  you run the script again (for example for "Acceptance"), expect `2 2`.
- **D14. `CreateTourCard` and owner id details (found in T3).**
  - `signedInUserIdProvider` is null for each status other than
    `authenticated` (`initial`, `requiresPasswordSetup`,
    `requiresProfileCompletion`, `error`), as the interface above specifies.
    So an owner who has not completed the profile sees no card until the
    profile is complete.
  - Riverpod 3 (locked 3.4.3) notifies the listeners of a dependent provider
    asynchronously. A `ProviderContainer` test must `await container.pump()`
    after it changes the auth state and before it checks the listener values.
    A widget test pumps frames, so it needs no extra step.
  - The card stacks its buttons at the full width (`Column` with
    `CrossAxisAlignment.stretch`), and the button labels wrap. This fits
    320 px with 2x text in English and Hindi, with both store buttons.
    QA keys: `qa.property_details.create_tour.action`,
    `qa.property_details.create_tour.appStore` and
    `qa.property_details.create_tour.playStore`. The card root has the
    semantics identifier `qa.property_details.create_tour`.
  - Only an exception is logged (`Create tour link failed: <type>`). A false
    result shows the toast and writes no log, as `_openStreetView` does.
  - The card reads `AppConfig.instance` in `build`. A test that renders the
    card for an owner must call `AppConfig.initialize` first.
    `property_details_view_test.dart`, `property_details_golden_test.dart`,
    `likes_two_pane_test.dart` and `explore_view_test.dart` already call it.
    `property_screen_harness.dart`, `explore_test_harness.dart` and
    `visits_view_test.dart` do not. Non-owner tests do not build the card,
    so they need no change.

- **D15. Card slot and harness overrides (found in T4).**
  - T4 continued from an interrupted attempt. Its uncommitted changes were
    correct. T4 checked them, ran the gates again and committed them.
  - The slot is one `Consumer` after the media block, as "Behavior" specifies.
    A check that always hid the card made the 4 owner tests fail and the 2
    non-owner tests pass. So the tests prove the owner rule.
  - `test/features/likes/presentation/views/likes_two_pane_test.dart` also
    gets `signedInUserIdProvider.overrideWithValue(null)`. It builds its own
    `ProviderContainer`, so the `pumpProviderApp` default does not reach it.
    Without the override, its 1280x800 test fails with "You must initialize
    the supabase instance". This is the "any other harness" case in T4.
  - The other tests that render `PropertyDetailsView` (router tests,
    `explore_view_test.dart`, `visits_view_test.dart`) need no change. They
    override `authProvider`, or they use a changed harness or `pumpProviderApp`.
  - The `pump` helper in `property_details_view_test.dart` takes an optional
    session override and adds it as a null-aware list element (`?session`).
    Without it, `pumpProviderApp` gives a guest.
  - Full suite after T4: `passed=3850 failed=0 skipped=0` in 247 suites
    (243 in the baseline, plus 4 new test files from T2 and T3). No `FAIL`
    line, so no new failure. The failures folder did not change.

- **D16. Docs wording for direct tour loads (found in T5).** The T5 text
  said "other https tour URLs load directly". `TourUrl.validate` accepts
  `http` and `https`, so `docs/api-contract.md` says "Other valid tour URLs
  (http or https) load directly". T5 added the `PD-008` row with
  `grep '^PD-008,' <plan> >> docs/feature_tracker.csv`, so the row is the
  exact plan line.

- **D17. Tours URLs load as the top-level document; supersedes the iframe
  part of D2 (review finding F1).** With D2, a tours URL loaded as a
  cross-origin iframe in the `loadHtmlString` shell. `TourWebView._pauseMedia`
  runs `document.querySelectorAll('video,audio')` in the top-level document
  only, and that script cannot reach elements in a cross-origin iframe. The
  tours embed page shows hotspot `<audio>` (with autoplay) and `<video>`
  (`HotspotContentModal.tsx`, `VideoPlayer.tsx`). So the audio kept playing on
  a hidden tab and in the background, against the `AGENTS.md` rule that a
  hidden view stops its media. Fix: `TourUrl.usesIframeShell(url)` is
  `isAllowedEmbedHost(url) && !isToursHost(url)`, and `TourWebView` uses it
  to choose the path. A tours URL loads with `loadRequest`, as it did before
  `429e371`, and `EmbedTourPage.tsx` supports that case. The tours host stays
  on `embedHostAllowlist`, so navigation to it stays allowed. Kuula keeps the
  shell. Other options were rejected: a `pause` postMessage needs a new
  command in `360-tours/web`, which is outside this lane; setting the iframe
  `src` to `about:blank` reloads the tour and loses the scene after each
  `inactive` state, and the shell `onload` would report `loaded` for the
  blank page. Tests: `tour_webview_test.dart` group "tours host media pause"
  (app background and TickerMode off both send the pause script to the
  controller that loaded the tours URL top-level; both tests fail with the
  old D2 routing), and `tour_url_test.dart` group `TourUrl.usesIframeShell`.
  Known gap, not changed: Kuula in the shell has the same pause gap; it is
  older than this lane.

## Outcomes

- What shipped:
  - A `virtual_tour_url` on `tours.360ghar.com` (`/embed/{tourId}` or
    `/view/{tourId}`) plays in `TourWebView` as the top-level document
    (`TourUrl.toursHost` on `embedHostAllowlist`, and
    `TourUrl.usesIframeShell` false for it, D17). The media pause script
    reaches its hotspot audio and video. Kuula keeps the iframe shell.
  - `AppConfig.toursAppStoreUrl` and `toursPlayStoreUrl` (keys
    `TOURS_APP_STORE_URL` and `TOURS_PLAY_STORE_URL`, empty by default). All
    five release payloads pass them.
  - `ToursAppLink.createTourUri` builds
    `https://api.360ghar.com/tours/create/{propertyId}` (`new` when there is
    no valid id). `storeLinksFor` gives the store buttons per platform.
  - `signedInUserIdProvider`, `PropertyModel.isOwnedBy` and `CreateTourCard`.
    The card shows on property details only for the property owner, after
    the media section. A failed launch shows the "Unable to open link" toast.
  - Docs: `docs/api-contract.md` ("Links"), `AGENTS.md` (environment keys),
    `docs/migration/property-details-tour.md`, and the `PD-008` row in
    `docs/feature_tracker.csv` (status `automated_verified`).
- Test counts: baseline `passed=3794 failed=0 skipped=0` in 243 suites. T5
  run `passed=3850 failed=0 skipped=0` in 247 suites (56 new tests in 4 new
  test files and in the changed test files).
- Coverage: line coverage 92.85 % (18065 of 19456 lines, sum of `LH:` over
  sum of `LF:` in `coverage/lcov.info`). The CI gate is 85 %.
- Pre-existing failures: none. The baseline has no failures, and the T4 and T5
  runs have no `FAIL` line. No golden image in `test/visual/failures/` was
  rewritten or added by T1 to T5.
- NOT-RUN (reasons in "NOT-RUN" above):
  - The universal link opens the 360 Tours app on a real device.
  - The backend fallback page at `https://api.360ghar.com/tours/create/{id}`.
  - A real `tours.360ghar.com` tour in a native WKWebView or Android WebView.
  - The store buttons against real store pages.
  - The GitHub Actions workflows and the Netlify build with the two new keys.

## Notes for the 360-tours root docs (returned by the lane, not written here)

- `FEATURES_AND_USER_FLOWS.md`: the 360Ghar app plays `tours.360ghar.com`
  tours from `virtual_tour_url` and shows the property owner a
  "Create 360 tour" card that opens `https://api.360ghar.com/tours/create/{propertyId}`.
  Store buttons show when the release sets `TOURS_APP_STORE_URL` and
  `TOURS_PLAY_STORE_URL`.
- `VERIFICATION_LOG.md`: list the NOT-RUN items above.

## Incoming virtual tour links

Android and iOS property associations can deliver the public website path
`https://360ghar.com/property/{id}/virtual-tour` to this app. Accept only
HTTPS on the exact main site or its www host and a positive property ID.
Discard incoming query strings and fragments. Preserve the intent as
`/property/{id}?tour=1` through any required account setup.

The property remains under the viewer. Open only a fresh matching listing's
first-party `/embed/{id}` or `/view/{id}` with its linked tour ID and no
query or fragment. Never launch an external tour automatically. Back or a
reported WebView load failure returns to the property. A missing link,
failed listing read, stale cache, account change or property mismatch must
not open a WebView. Rebuilding the property does not replay the intent.

Run `flutter test test/core/services/deep_link_service_test.dart
test/core/routes/app_router_lifecycle_test.dart`. These tests use fake
platform delegates. Verify real Universal Links, Android App Links and
WebGL touch input separately on physical devices.
