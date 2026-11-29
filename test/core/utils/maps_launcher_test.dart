import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/utils/maps_launcher.dart';
import '../../helpers/provider_test_app.dart';

void main() {
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final launched = <String>[];
  var opens = <String, bool>{};

  setUp(() {
    launched.clear();
    opens = {};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        final url = (call.arguments as Map?)?['url']?.toString() ?? '';
        if (call.method == 'launch' || call.method == 'launchUrl') launched.add(url);
        return opens[Uri.parse(url).scheme] ?? false;
      },
    );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      null,
    );
  });

  Future<void> tapOpen(WidgetTester tester) async {
    await tester.pumpProviderApp(
      Builder(
        builder: (context) => TextButton(
          onPressed: () =>
              openDirections(context, latitude: 28.4, longitude: 77.0, label: 'Sector 54'),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('Android tries geo: first and falls back to the web URL', variant: android, (
    tester,
  ) async {
    opens = {'https': true};
    await tapOpen(tester);

    expect(launched, hasLength(2));
    expect(launched.first, startsWith('geo:28.4,77.0'));
    expect(launched.last, contains('destination=28.4,77.0'));
    expect(find.text('Unable to open maps'), findsNothing);
  });

  testWidgets('a warning shows when no maps target opens', variant: android, (tester) async {
    await tapOpen(tester);

    expect(launched, hasLength(2));
    expect(find.text('Unable to open maps'), findsOneWidget);
  });
}
