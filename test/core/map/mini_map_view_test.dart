import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/map/mini_map_view.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../helpers/fake_explore_map_platform.dart';
import '../../helpers/provider_test_app.dart';

void main() {
  late List<FakeExploreMapPlatform> maps;
  setUp(() {
    maps = [];
    final original = MapLibrePlatform.createInstance;
    MapLibrePlatform.createInstance = () {
      maps.add(FakeExploreMapPlatform());
      return maps.last;
    };
    addTearDown(() => MapLibrePlatform.createInstance = original);
  });

  Widget page(double above) => Scaffold(
    body: SingleChildScrollView(
      child: Column(
        children: [
          SizedBox(height: above),
          const SizedBox(height: 200, child: MiniMapView(latitude: 28.44, longitude: 77.1)),
          const SizedBox(height: 900),
        ],
      ),
    ),
  );

  testWidgets('a map below the fold starts once, when the page is scrolled near it', (
    tester,
  ) async {
    await tester.pumpProviderApp(page(2000));
    await tester.pump();
    expect(maps, isEmpty);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -300));
    await tester.pump();
    expect(maps, isEmpty);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, -1400));
    await tester.pump();
    expect(maps, hasLength(1));

    // It stays when the page goes back up.
    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 1700));
    await tester.pump();
    expect(find.byType(MapLibreMap, skipOffstage: false), findsOneWidget);
    expect(maps, hasLength(1));
  });

  testWidgets('a map starts when the content above it shrinks, without a scroll', (tester) async {
    const near = 600 + 250; // The test screen, and how far below it a map starts.
    for (var seed = 0; seed < 40; seed++) {
      final random = Random(seed);
      maps.clear();
      late StateSetter resize;
      var above = near + 1.0 + random.nextInt(2000);
      await tester.pumpProviderApp(
        SingleChildScrollView(
          key: ValueKey(seed),
          child: Column(
            children: [
              StatefulBuilder(
                builder: (context, setState) {
                  resize = setState;
                  return SizedBox(height: above);
                },
              ),
              const SizedBox(height: 200, child: MiniMapView(latitude: 28.44, longitude: 77.1)),
              const SizedBox(height: 900),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(maps, isEmpty, reason: 'seed $seed, start $above');

      var started = false;
      for (var step = 0; step < 5; step++) {
        resize(() => above = random.nextInt(3000).toDouble());
        await tester.pumpAndSettle();
        started |= above <= near;
        expect(maps, hasLength(started ? 1 : 0), reason: 'seed $seed, step $step, above $above');
      }
    }
  });

  testWidgets('a map built under another page starts when that page closes', (tester) async {
    await tester.pumpProviderApp(
      Navigator(
        onGenerateInitialRoutes: (_, _) => [
          MaterialPageRoute<void>(builder: (_) => page(100)),
          MaterialPageRoute<void>(builder: (_) => const Scaffold()),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final navigator = tester.state<NavigatorState>(find.byType(Navigator).last);
    navigator.pop();
    await tester.pumpAndSettle();
    expect(maps, hasLength(1));
  });

  testWidgets('a map on the first screen, or outside a scroll view, starts at once', (
    tester,
  ) async {
    await tester.pumpProviderApp(page(100));
    await tester.pump();
    expect(maps, hasLength(1));

    await tester.pumpProviderApp(
      const MiniMapView(key: ValueKey(2), latitude: 28.44, longitude: 77.1),
    );
    await tester.pump();
    expect(maps, hasLength(2));
  });
}
