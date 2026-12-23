import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/config/app_config.dart';
import 'package:ghar360/core/controllers/auth_controller.dart';
import 'package:ghar360/core/data/models/auth_status.dart';
import 'package:ghar360/core/data/models/property_model.dart';
import 'package:ghar360/core/providers/app_database_provider.dart';
import 'package:ghar360/core/providers/auth_providers.dart';
import 'package:ghar360/core/providers/network_providers.dart';
import 'package:ghar360/core/providers/pending_actions_provider.dart';
import 'package:ghar360/core/routes/app_pages.dart';
import 'package:ghar360/core/routes/route_policy.dart';
import 'package:ghar360/core/services/deep_link_service.dart';
import 'package:ghar360/core/translations/app_localizations.dart';
import 'package:ghar360/core/utils/image_cache_service.dart';
import 'package:ghar360/features/properties/application/swipe_history.dart';
import 'package:ghar360/features/property_details/presentation/controllers/property_details_controller.dart';
import 'package:ghar360/features/property_details/presentation/views/property_details_view.dart';
import 'package:ghar360/features/tour/presentation/views/tour_view.dart';
import 'package:ghar360/features/visits/presentation/controllers/visits_controller.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/api_fixtures.dart';
import '../../helpers/auth_form_harness.dart';
import '../../helpers/auth_test_harness.dart' show profile;
import '../../helpers/fake_webview_platform.dart';
import '../../helpers/image_test_cache.dart';
import '../../helpers/location_test_harness.dart';
import '../../helpers/property_screen_harness.dart' show ScreenHistory;
import '../../helpers/visits_test_support.dart' show SeededPendingActions, SeededVisitsController;

class _PublicDetail extends PropertyDetailsController {
  _PublicDetail(super.propertyId, this.initial);
  final PropertyDetailsState initial;
  void emit(PropertyDetailsState next) => state = next;
  @override
  PropertyDetailsState build() => initial;
}

void main() {
  late AuthFormHarness auth;
  late PropertyDetailsState detail;
  late ProviderContainer container;
  late GoRouter router;
  late LocationTestDatabase database;
  const tour = 'https://kuula.co/share/example?logo=0&autorotate=1';
  setUp(() {
    installFakeWebViewPlatform();
    detail = const PropertyDetailsState(phase: PropertyDetailPhase.failed);
    auth = AuthFormHarness();
    database = LocationTestDatabase();
    database.preferences['has_seen_onboarding'] = true;
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(database),
        storageScopeProvider.overrideWith(() => LocationScopeNotifier(database)),
        authProvider.overrideWith(() => auth.session),
        authRepositoryProvider.overrideWithValue(auth.repository),
        profileRepositoryProvider.overrideWithValue(auth.profiles),
        imageCacheServiceProvider.overrideWithValue(ImageTestCache().service),
        swipeHistoryProvider.overrideWith(ScreenHistory.new),
        visitsProvider.overrideWith(
          () => SeededVisitsController(VisitsState(phase: VisitLoadPhase.content)),
        ),
        pendingActionsProvider.overrideWith(SeededPendingActions.new),
        for (final id in [1, 42, 99])
          propertyDetailsProvider(id).overrideWith(() => _PublicDetail(id, detail)),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    auth.close();
    uninstallFakeWebViewPlatform();
  });
  Future<void> pump(WidgetTester tester, String location, {Object? extra}) async {
    router = container.read(appRouterProvider);
    router.go(location, extra: extra);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          locale: const Locale('en', 'US'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
        ),
      ),
    );
    // WebView readiness has a timeout; route transitions do not require it.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> unmount(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  }

  for (final kuula in [false, true]) {
    testWidgets('guest opens the property gallery tour in ${kuula ? 'Kuula' : '360 Tours'}', (
      tester,
    ) async {
      AppConfig.initialize(
        overrides: {'API_BASE_URL': 'https://test.invalid', 'GOOGLE_PLACES_API_KEY': ''},
      );
      addTearDown(AppConfig.resetForTest);
      tester.view.physicalSize = const Size(800, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final listing = pageItems(apiFixture('properties')['list_page']).first;
      expect(listing['tour_id'], isNotNull);
      final url = kuula ? tour : 'https://tours.360ghar.com/embed/${listing['tour_id']}';
      final property = PropertyModel.fromJson({...listing, 'virtual_tour_url': url});
      await pump(tester, '/property-details?id=1', extra: property);
      expect(lastWebViewController, isNull);
      expect(find.text('Create 360 tour'), findsNothing);

      await tester.tap(find.text('360° Virtual Tour'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.widget<TourView>(find.byType(TourView)).url, url);
      final webView = lastWebViewController!;
      if (kuula) {
        expect(webView.loadHtmlStringCalls, 1);
        expect(webView.lastLoadedHtml, contains('src="${htmlEscape.convert(url)}"'));
        expect(webView.loadRequestCalls, 0);
      } else {
        expect(webView.loadRequestCalls, 1);
        expect(webView.lastLoadedUri, Uri.parse(url));
        expect(webView.loadHtmlStringCalls, 0);
      }
      await unmount(tester);
    });
  }

  group('verified property tour links', () {
    const target = 'https://tours.360ghar.com/embed/tour-42';
    const route = '/property/42?tour=1';
    PropertyDetailsState listing({
      String? url = target,
      String? id = 'tour-42',
      bool stale = false,
    }) {
      final row = pageItems(apiFixture('properties')['list_page']).first;
      return PropertyDetailsState(
        phase: PropertyDetailPhase.content,
        stale: stale,
        property: PropertyModel.fromJson({
          ...row,
          'id': 42,
          'tour_id': id,
          'virtual_tour_url': url,
        }),
      );
    }

    setUp(() {
      AppConfig.initialize(
        overrides: {'API_BASE_URL': 'https://test.invalid', 'GOOGLE_PLACES_API_KEY': ''},
      );
      addTearDown(AppConfig.resetForTest);
    });

    test('mandatory setup retains only the property and tour intent', () {
      final login = authRedirect(
        status: AuthStatus.requiresPasswordSetup,
        onboardingComplete: true,
        location: Uri.parse('$route&url=https://other.test'),
      );
      expect(Uri.parse(login!).queryParameters['from'], route);
    });

    for (final fail in [false, true]) {
      testWidgets('waits for fresh data and consumes once (load failure $fail)', (tester) async {
        detail = listing(stale: true);
        await pump(tester, route);
        expect(lastWebViewController, isNull);
        final notifier = container.read(propertyDetailsProvider(42).notifier) as _PublicDetail;
        notifier.emit(listing());
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(lastWebViewController?.lastLoadedUri, Uri.parse(target));
        if (fail) {
          lastNavigationDelegate!.webResourceErrorCallback!(FakeWebResourceError());
        } else {
          router.pop();
        }
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        notifier.emit(listing());
        await tester.pump();
        await tester.pump();
        expect(find.byType(TourView), findsNothing);
        expect(tester.widget<PropertyDetailsView>(find.byType(PropertyDetailsView)).propertyId, 42);
        await unmount(tester);
      });
    }

    testWidgets('signed-in entry opens a current view link once', (tester) async {
      auth.session.initial = AuthState(status: AuthStatus.authenticated, user: profile());
      final view = target.replaceFirst('/embed/', '/view/');
      detail = listing(url: view);
      await pump(tester, route);
      await tester.pump();
      expect(lastWebViewController?.lastLoadedUri, Uri.parse(view));
      expect(lastWebViewController?.loadRequestCalls, 1);
      await unmount(tester);
    });

    testWidgets('an account change before navigation cancels the handoff', (tester) async {
      detail = const PropertyDetailsState();
      await pump(tester, route);
      final notifier = container.read(propertyDetailsProvider(42).notifier) as _PublicDetail;
      notifier.emit(listing());
      (container.read(storageScopeProvider.notifier) as LocationScopeNotifier).change('next');
      await tester.pump();
      await tester.pump();
      expect(lastWebViewController, isNull);
      await unmount(tester);
    });

    for (final key in ['absent', 'external', 'unlinked', 'mismatch', 'failed', 'query', 'editor']) {
      testWidgets('$key falls back to the property without opening a web page', (tester) async {
        detail = switch (key) {
          'absent' => listing(url: null),
          'external' => listing(url: tour),
          'query' => listing(url: '$target?token=discard'),
          'editor' => listing(url: 'https://tours.360ghar.com/tours/tour-42/edit'),
          'unlinked' => listing(id: null),
          'mismatch' => listing(id: 'other'),
          _ => detail,
        };
        await pump(tester, route);
        final notifier = container.read(propertyDetailsProvider(42).notifier) as _PublicDetail;
        notifier.emit(listing());
        await tester.pump();
        await tester.pump();
        expect(lastWebViewController, isNull);
        expect(tester.widget<PropertyDetailsView>(find.byType(PropertyDetailsView)).propertyId, 42);
        await unmount(tester);
      });
    }
  });

  testWidgets('guest can open a validated tour from extra and cold reconstruction', (tester) async {
    await pump(tester, '/tour', extra: {'url': tour, 'title': 'Public tour'});
    expect(router.state.uri.path, '/tour');
    expect(router.state.uri.queryParameters, {'url': tour, 'title': 'Public tour'});
    expect(tester.widget<TourView>(find.byType(TourView)).url, tour);
    router.go(tourRouteLocation(tour)!);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TourView>(find.byType(TourView)).url, tour);
    await unmount(tester);
  });

  testWidgets('mandatory auth gates preserve the complete tour destination', (tester) async {
    auth.session.initial = AuthState(status: AuthStatus.requiresPasswordSetup, user: profile());
    await pump(tester, '/tour', extra: tour);
    expect(router.state.uri.path, '/set-password');
    final destination = router.state.uri.queryParameters['from'];
    expect(destination, tourRouteLocation(tour));
    auth.session.set(
      AuthState(status: AuthStatus.requiresProfileCompletion, user: profile('account-a', false)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(router.state.uri.path, '/profile-completion');
    expect(router.state.uri.queryParameters['from'], destination);
    auth.session.set(AuthState(status: AuthStatus.authenticated, user: profile()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(router.state.uri.toString(), destination);
    expect(tester.widget<TourView>(find.byType(TourView)).url, tour);
    await unmount(tester);
  });

  testWidgets('cold public property and warm notification remain public before auth', (
    tester,
  ) async {
    auth.session.initial = const AuthState(status: AuthStatus.initial);
    database.preferences['has_seen_onboarding'] = false;
    final cold = DeepLinkService.propertyPathForUri(Uri.parse('https://360ghar.com/p/42'))!;
    await pump(tester, cold);
    expect(router.state.uri.path, '/property/42');
    expect(tester.widget<PropertyDetailsView>(find.byType(PropertyDetailsView)).propertyId, 42);
    router.go(notificationDestination({'property_id': 99})!);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(router.state.uri.path, '/property/99');
    expect(tester.widget<PropertyDetailsView>(find.byType(PropertyDetailsView)).propertyId, 99);
    auth.session.set(const AuthState(status: AuthStatus.unauthenticated));
    await tester.pump();
    expect(router.state.uri.path, '/property/99');
    await unmount(tester);
  });

  testWidgets('mandatory password form resets on account identity change', (tester) async {
    auth.session.initial = AuthState(status: AuthStatus.requiresPasswordSetup, user: profile());
    await pump(tester, '/set-password');
    final input = find.byKey(const ValueKey('qa.auth.set_password.password_input'));
    await tester.enterText(input, 'AccountASecret1!');
    auth.session.set(
      AuthState(status: AuthStatus.requiresPasswordSetup, user: profile('account-b')),
    );
    (container.read(storageScopeProvider.notifier) as LocationScopeNotifier).change('b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TextFormField>(input).controller!.text, isEmpty);
    expect(router.state.uri.path, '/set-password');
    await unmount(tester);
  });

  testWidgets('account-keyed edit and feedback forms discard prior account drafts', (tester) async {
    auth.session.initial = AuthState(status: AuthStatus.authenticated, user: profile());
    await pump(tester, '/edit-profile');
    final name = find.byKey(const ValueKey('qa.profile.edit.full_name_input'));
    expect(name, findsOneWidget);
    await tester.enterText(name, 'Account A draft');
    auth.session.set(AuthState(status: AuthStatus.authenticated, user: profile('account-b')));
    (container.read(storageScopeProvider.notifier) as LocationScopeNotifier).change('b');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TextFormField>(name).controller!.text, isNot('Account A draft'));
    router.go('/feedback');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final title = find.byKey(const ValueKey('qa.profile.feedback.title_input'));
    await tester.enterText(title, 'Account B draft');
    auth.session.set(AuthState(status: AuthStatus.authenticated, user: profile('account-c')));
    (container.read(storageScopeProvider.notifier) as LocationScopeNotifier).change('c');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<TextFormField>(title).controller!.text, isEmpty);
    await unmount(tester);
  });

  testWidgets('sign-out on an account screen lands on guest Discover, not a wall', (tester) async {
    auth.session.initial = AuthState(status: AuthStatus.authenticated, user: profile());
    await pump(tester, '/edit-profile');
    expect(router.state.uri.path, '/edit-profile');
    auth.session.set(const AuthState(status: AuthStatus.unauthenticated));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(router.state.uri.path, '/discover');
    await unmount(tester);
  });
}
