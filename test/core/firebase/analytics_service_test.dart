import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/firebase/analytics_service.dart';
import 'package:ghar360/core/firebase/firebase_runtime_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AnalyticsService (Firebase disabled)', () {
    late bool prevEnabled;
    late bool prevReady;

    setUp(() {
      prevEnabled = FirebaseRuntimeState.isEnabled;
      prevReady = FirebaseRuntimeState.isReady;
      FirebaseRuntimeState.isEnabled = false;
      FirebaseRuntimeState.isReady = false;
    });

    tearDown(() {
      FirebaseRuntimeState.isEnabled = prevEnabled;
      FirebaseRuntimeState.isReady = prevReady;
    });

    test('setUserId completes without throwing', () async {
      await expectLater(AnalyticsService.setUserId('user-1'), completes);
    });

    test('setUserId with null completes without throwing', () async {
      await expectLater(AnalyticsService.setUserId(null), completes);
    });

    test('logVital completes without throwing', () async {
      await expectLater(AnalyticsService.logVital('test_event', params: {'value': 1}), completes);
    });

    test('logVital without params completes without throwing', () async {
      await expectLater(AnalyticsService.logVital('test_event'), completes);
    });

    test('likeProperty completes without throwing', () async {
      await expectLater(AnalyticsService.likeProperty('prop-1'), completes);
    });

    test('appLaunchComplete completes without throwing', () async {
      await expectLater(AnalyticsService.appLaunchComplete(durationMs: 1200), completes);
    });
  });
}
