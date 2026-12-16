// Widget tests for [CreateTourCard], the owner's "Create 360 tour" entry point.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/config/app_config.dart';
import 'package:ghar360/core/design/app_design_theme.dart';
import 'package:ghar360/features/property_details/presentation/widgets/create_tour_card.dart';
import '../../../../helpers/provider_test_app.dart';

const _createUrl = 'https://api.360ghar.com/tours/create/100';
const _appStoreUrl = 'https://apps.apple.com/app/id1';
const _playStoreUrl = 'https://play.google.com/store/apps/details?id=tours';

const _title = 'Create a 360 tour';
const _action = 'Create 360 tour';
const _appStoreLabel = 'Get 360 Tours on the App Store';
const _playStoreLabel = 'Get 360 Tours on Google Play';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final calls = <MethodCall>[];
  final launched = <String>[];

  /// Answers each launch with [opened], or throws a [PlatformException] when [fails].
  /// With a [gate], the answer waits until the test completes the gate.
  void mockLauncher({bool opened = true, bool fails = false, Completer<void>? gate}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call);
        if (call.method == 'launch' || call.method == 'launchUrl') {
          final url = (call.arguments as Map?)?['url']?.toString();
          if (url != null) launched.add(url);
          await gate?.future;
          if (fails) throw PlatformException(code: 'ACTIVITY_NOT_FOUND');
          return opened;
        }
        return null;
      },
    );
  }

  void configure({String appStore = '', String playStore = ''}) {
    AppConfig.initialize(
      overrides: {'TOURS_APP_STORE_URL': appStore, 'TOURS_PLAY_STORE_URL': playStore},
      debugEnv: const {},
    );
  }

  setUp(() {
    calls.clear();
    launched.clear();
    configure();
    mockLauncher();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    );
    AppConfig.resetForTest();
  });

  Future<void> pumpCard(
    WidgetTester tester, {
    Locale locale = const Locale('en', 'US'),
    ThemeData? theme,
    double textScale = 1,
  }) async {
    await tester.pumpProviderApp(
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: CreateTourCard(propertyId: 100),
        ),
      ),
      locale: locale,
      theme: theme ?? AppDesignTheme.light(),
      textScale: textScale,
    );
    await tester.pump();
  }

  /// Taps [finder] and lets the launch and its toast settle.
  Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('shows the title, the body and the action in a QA-tagged section', (tester) async {
    await pumpCard(tester);

    expect(find.bySemanticsIdentifier('qa.property_details.create_tour'), findsOneWidget);
    expect(find.text(_title), findsOneWidget);
    expect(
      find.text(
        'Capture this home with the 360 Tours app. When you publish the tour, it shows on '
        'this listing.',
      ),
      findsOneWidget,
    );
    expect(find.widgetWithText(FilledButton, _action), findsOneWidget);
  });

  testWidgets('tapping the action opens the create link outside the app', (tester) async {
    await pumpCard(tester);

    await tapAndSettle(tester, find.widgetWithText(FilledButton, _action));

    expect(launched, [_createUrl]);
    final arguments = calls.single.arguments as Map;
    // LaunchMode.externalApplication: no in-app browser and no web view.
    expect(arguments['useSafariVC'], isFalse);
    expect(arguments['useWebView'], isFalse);
    expect(arguments['universalLinksOnly'], isFalse);
    // No canLaunchUrl probe before the launch.
    expect(calls.map((call) => call.method), ['launch']);
    expect(find.text('Unable to open link'), findsNothing);
  });

  testWidgets('an empty store configuration shows no store button', (tester) async {
    await pumpCard(tester);

    expect(find.byType(OutlinedButton), findsNothing);
    expect(find.text(_appStoreLabel), findsNothing);
    expect(find.text(_playStoreLabel), findsNothing);
  });

  testWidgets('Android with both store URLs shows Google Play only', (tester) async {
    expect(defaultTargetPlatform, TargetPlatform.android);
    configure(appStore: _appStoreUrl, playStore: _playStoreUrl);
    await pumpCard(tester);

    expect(find.byType(OutlinedButton), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, _playStoreLabel), findsOneWidget);
    expect(find.text(_appStoreLabel), findsNothing);

    await tapAndSettle(tester, find.widgetWithText(OutlinedButton, _playStoreLabel));

    expect(launched, [_playStoreUrl]);
  });

  testWidgets('iOS with both store URLs shows the App Store only and opens it', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      configure(appStore: _appStoreUrl, playStore: _playStoreUrl);
      await pumpCard(tester);

      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, _appStoreLabel), findsOneWidget);
      expect(find.text(_playStoreLabel), findsNothing);

      await tapAndSettle(tester, find.widgetWithText(OutlinedButton, _appStoreLabel));

      expect(launched, [_appStoreUrl]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('an unsafe store URL hides its button', (tester) async {
    configure(playStore: 'http://play.google.com/store/apps/details?id=tours');
    await pumpCard(tester);

    expect(find.byType(OutlinedButton), findsNothing);
  });

  testWidgets('a launch that returns false shows the unable to open link toast', (tester) async {
    mockLauncher(opened: false);
    await pumpCard(tester);

    await tapAndSettle(tester, find.widgetWithText(FilledButton, _action));

    expect(launched, [_createUrl]);
    expect(find.text('Error'), findsOneWidget);
    expect(find.text('Unable to open link'), findsOneWidget);
  });

  testWidgets('a launch that throws shows the unable to open link toast', (tester) async {
    mockLauncher(fails: true);
    configure(playStore: _playStoreUrl);
    await pumpCard(tester);

    await tapAndSettle(tester, find.widgetWithText(OutlinedButton, _playStoreLabel));

    expect(launched, [_playStoreUrl]);
    expect(find.text('Unable to open link'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final fails in [false, true]) {
    testWidgets('a card removed before the launch fails does not use its context '
        '(${fails ? 'throws' : 'returns false'})', (tester) async {
      final gate = Completer<void>();
      mockLauncher(opened: false, fails: fails, gate: gate);
      await pumpCard(tester);

      await tester.tap(find.widgetWithText(FilledButton, _action));
      await tester.pump();
      expect(launched, [_createUrl]);
      // The screen closes before the launch result arrives.
      await tester.pumpWidget(const SizedBox.shrink());
      gate.complete();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Unable to open link'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Hindi shows the Hindi texts', (tester) async {
    configure(playStore: _playStoreUrl);
    await pumpCard(tester, locale: const Locale('hi', 'IN'));

    expect(find.text('एक 360 टूर बनाएं'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '360 टूर बनाएं'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Google Play से 360 Tours पाएं'), findsOneWidget);
    expect(find.text(_title), findsNothing);
  });

  group('fits 320 px width with 2x text', () {
    for (final (name, locale, theme) in [
      ('English, light', const Locale('en', 'US'), AppDesignTheme.light()),
      ('Hindi, dark', const Locale('hi', 'IN'), AppDesignTheme.dark()),
    ]) {
      testWidgets(name, (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // A desktop platform shows both store buttons, the widest case.
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          configure(appStore: _appStoreUrl, playStore: _playStoreUrl);
          await pumpCard(tester, locale: locale, theme: theme, textScale: 2);

          expect(tester.takeException(), isNull);
          expect(find.byType(OutlinedButton), findsNWidgets(2));
          final card = tester.getRect(find.byType(CreateTourCard));
          expect(card.right, lessThanOrEqualTo(320));
          for (final button in [
            find.byType(FilledButton),
            find.byType(OutlinedButton).first,
            find.byType(OutlinedButton).last,
          ]) {
            final rect = tester.getRect(button);
            expect(rect.left, greaterThanOrEqualTo(card.left));
            expect(rect.right, lessThanOrEqualTo(card.right));
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      });
    }
  });
}
