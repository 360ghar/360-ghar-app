import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/firebase/firebase_runtime_state.dart';
import 'package:ghar360/core/firebase/remote_config_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('RemoteConfigService (Firebase not ready)', () {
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

    test('initializeAndFetch is a no-op when Firebase not ready', () async {
      await expectLater(RemoteConfigService.initializeAndFetch(), completes);
    });

    // Feature toggles
    test('analyticsEnabled defaults to false', () {
      expect(RemoteConfigService.analyticsEnabled, isFalse);
    });

    test('performanceEnabled defaults to false', () {
      expect(RemoteConfigService.performanceEnabled, isFalse);
    });

    test('crashlyticsEnabled defaults to true', () {
      expect(RemoteConfigService.crashlyticsEnabled, isTrue);
    });

    test('iamEnabled defaults to false', () {
      expect(RemoteConfigService.iamEnabled, isFalse);
    });
  });
}
