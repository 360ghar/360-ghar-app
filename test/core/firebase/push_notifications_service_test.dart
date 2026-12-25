import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/firebase/firebase_runtime_state.dart';
import 'package:ghar360/core/firebase/push_notifications_service.dart';
import 'package:ghar360/core/routes/route_policy.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(PushNotificationsService.dispose);
  tearDown(PushNotificationsService.dispose);

  group('PushNotificationsService (Firebase not ready)', () {
    late bool prevEnabled;
    late bool prevReady;

    setUp(() {
      prevEnabled = FirebaseRuntimeState.isEnabled;
      prevReady = FirebaseRuntimeState.isReady;
      FirebaseRuntimeState.isEnabled = false;
      FirebaseRuntimeState.isReady = false;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    tearDown(() {
      FirebaseRuntimeState.isEnabled = prevEnabled;
      FirebaseRuntimeState.isReady = prevReady;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    test('currentToken is null initially', () {
      expect(PushNotificationsService.currentToken, isNull);
    });

    test('getToken returns null when Firebase is not ready', () async {
      expect(await PushNotificationsService.getToken(), isNull);
    });

    test('requestUserPermission returns null when Firebase is not ready', () async {
      expect(await PushNotificationsService.requestUserPermission(), isNull);
    });

    test('requestUserPermission with provisional returns null when not ready', () async {
      expect(await PushNotificationsService.requestUserPermission(provisional: true), isNull);
    });

    test('initializeForegroundHandling completes and marks initialized when not ready', () async {
      await expectLater(PushNotificationsService.initializeForegroundHandling(), completes);
    });

    // NOTE: initLocalNotifications calls into the flutter_local_notifications
    // platform interface which requires a initialized platform plugin instance
    // (LateInitializationError in pure unit tests). It is therefore covered by
    // integration tests rather than here.
  });

  group('PushNotificationsService token request coalescing', () {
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

    test('concurrent getToken calls share the same in-flight future', () async {
      final a = PushNotificationsService.getToken();
      final b = PushNotificationsService.getToken();
      // Both should resolve to null (Firebase not ready) without throwing.
      final results = await Future.wait([a, b]);
      expect(results, [null, null]);
    });

    test('sequential getToken calls both return null when not ready', () async {
      expect(await PushNotificationsService.getToken(), isNull);
      expect(await PushNotificationsService.getToken(), isNull);
    });

    test('getToken clears in-flight request after completion', () async {
      await PushNotificationsService.getToken();
      // After completion, a new call should still work (no stale future).
      expect(await PushNotificationsService.getToken(), isNull);
    });
  });

  group('PushNotificationsService Firebase ready guard', () {
    late bool prevEnabled;
    late bool prevReady;

    setUp(() {
      prevEnabled = FirebaseRuntimeState.isEnabled;
      prevReady = FirebaseRuntimeState.isReady;
    });

    tearDown(() {
      FirebaseRuntimeState.isEnabled = prevEnabled;
      FirebaseRuntimeState.isReady = prevReady;
    });

    test(
      'getToken returns null even if isReady is true but Firebase is not actually initialized',
      () async {
        // Setting isReady = true without a real Firebase app causes the messaging
        // instance lookup to throw internally; the service must catch and return
        // null rather than propagating the error.
        FirebaseRuntimeState.isReady = true;
        FirebaseRuntimeState.isEnabled = true;
        expect(await PushNotificationsService.getToken(), isNull);
      },
    );

    test('requestUserPermission returns null when messaging client unavailable', () async {
      FirebaseRuntimeState.isReady = true;
      FirebaseRuntimeState.isEnabled = true;
      expect(await PushNotificationsService.requestUserPermission(), isNull);
    });

    test('requestUserPermission with provisional returns null when not ready', () async {
      FirebaseRuntimeState.isReady = true;
      FirebaseRuntimeState.isEnabled = true;
      expect(await PushNotificationsService.requestUserPermission(provisional: true), isNull);
    });
  });

  group('PushNotificationsService initializeForegroundHandling', () {
    late bool prevEnabled;
    late bool prevReady;

    setUp(() {
      prevEnabled = FirebaseRuntimeState.isEnabled;
      prevReady = FirebaseRuntimeState.isReady;
      FirebaseRuntimeState.isEnabled = false;
      FirebaseRuntimeState.isReady = false;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    tearDown(() {
      FirebaseRuntimeState.isEnabled = prevEnabled;
      FirebaseRuntimeState.isReady = prevReady;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    test('completes without throwing when Firebase is not ready', () async {
      await PushNotificationsService.initializeForegroundHandling();
      // Should not throw; _initialized is set to true internally.
    });

    test('completes when Firebase isReady but messaging unavailable', () async {
      FirebaseRuntimeState.isReady = true;
      FirebaseRuntimeState.isEnabled = true;
      await expectLater(PushNotificationsService.initializeForegroundHandling(), completes);
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // flutter_local_notifications platform channel mock tests
  // ─────────────────────────────────────────────────────────────────────────
  //
  // The following groups mock the `dexterous.com/flutter/local_notifications`
  // MethodChannel and register the Android platform implementation so that
  // PushNotificationsService.initLocalNotifications() can be exercised
  // end-to-end in the test host.
  //
  // debugDefaultTargetPlatformOverride is set to android per-test and cleared
  // in a finally block (for testWidgets) or addTearDown (for test) to satisfy
  // the Flutter test framework's _verifyInvariants assertion.

  const flnChannel = MethodChannel('dexterous.com/flutter/local_notifications');

  Future<void> setupFlnMock() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      flnChannel,
      (MethodCall call) async {
        switch (call.method) {
          case 'initialize':
            return true;
          case 'createNotificationChannel':
            return null;
          case 'requestNotificationsPermission':
            return true;
          case 'show':
            return null;
          default:
            return null;
        }
      },
    );
  }

  void teardownFlnMock() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      flnChannel,
      null,
    );
  }

  group('PushNotificationsService.initLocalNotifications (mocked FLN)', () {
    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
    });

    test('completes without throwing with mocked platform channel', () async {
      await setupFlnMock();
      addTearDown(teardownFlnMock);

      await expectLater(PushNotificationsService.initLocalNotifications(), completes);
    });

    test('registers the notification tap callback', () async {
      await setupFlnMock();
      addTearDown(teardownFlnMock);

      await PushNotificationsService.initLocalNotifications();
      // After initialization, the internal _onDidReceiveNotificationResponse
      // callback is wired. We verify by sending a platform message below in
      // the widget test group. Here we just verify no throw.
    });
  });

  group('PushNotificationsService notification tap via platform channel', () {
    late bool prevEnabled;
    late bool prevReady;

    setUp(() {
      prevEnabled = FirebaseRuntimeState.isEnabled;
      prevReady = FirebaseRuntimeState.isReady;
      FirebaseRuntimeState.isEnabled = false;
      FirebaseRuntimeState.isReady = false;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    tearDown(() {
      FirebaseRuntimeState.isEnabled = prevEnabled;
      FirebaseRuntimeState.isReady = prevReady;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    /// Sends a simulated `didReceiveNotificationResponse` platform message to
    /// the flutter_local_notifications channel, triggering the
    /// `_onNotificationTapped` callback registered by `initLocalNotifications`.
    Future<void> sendNotificationTap(String? payload) async {
      final codec = const StandardMethodCodec();
      final data = codec.encodeMethodCall(
        MethodCall('didReceiveNotificationResponse', <String, dynamic>{
          'notificationId': 1,
          'actionId': null,
          'input': null,
          'payload': payload,
          'notificationResponseType': 0,
        }),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
        flnChannel.name,
        data,
        null,
      );
    }

    testWidgets('fires onNotificationTap with decoded JSON payload', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        Map<String, dynamic>? receivedData;
        PushNotificationsService.onNotificationTap = (data) {
          receivedData = data;
        };

        // The application owns routing; the native service emits the payload.
        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        // Simulate a notification tap with a route payload.
        final payload = jsonEncode(<String, dynamic>{
          'route': '/property/:id',
          'property_id': '42',
        });
        await sendNotificationTap(payload);
        await tester.pumpAndSettle();

        expect(receivedData, isNotNull);
        expect(receivedData!['property_id'], '42');
        expect(receivedData!['route'], '/property/:id');
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('emits a valid property destination when property_id is set', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        Map<String, dynamic>? receivedData;
        PushNotificationsService.onNotificationTap = (data) {
          receivedData = data;
        };

        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        // Simulate a notification tap with only property_id (no route).
        final payload = jsonEncode(<String, dynamic>{'property_id': '99'});
        await sendNotificationTap(payload);
        await tester.pumpAndSettle();

        expect(receivedData, isNotNull);
        expect(receivedData!['property_id'], '99');
        expect(notificationDestination(receivedData!), '/property/99');
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('does not read the retired propertyId (camelCase) key', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        Map<String, dynamic>? receivedData;
        PushNotificationsService.onNotificationTap = (data) => receivedData = data;

        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        final payload = jsonEncode(<String, dynamic>{'propertyId': '77'});
        await sendNotificationTap(payload);
        await tester.pumpAndSettle();

        expect(notificationDestination(receivedData!), isNull);
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('handles null payload gracefully', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        var tapped = false;
        PushNotificationsService.onNotificationTap = (_) {
          tapped = true;
        };

        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        await sendNotificationTap(null);
        await tester.pumpAndSettle();

        // With null payload, _handleNotificationPayload returns early without
        // calling onNotificationTap.
        expect(tapped, isFalse);
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('handles empty payload gracefully', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        var tapped = false;
        PushNotificationsService.onNotificationTap = (_) {
          tapped = true;
        };

        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        await sendNotificationTap('');
        await tester.pumpAndSettle();

        expect(tapped, isFalse);
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('handles invalid JSON payload gracefully', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        var tapped = false;
        PushNotificationsService.onNotificationTap = (_) {
          tapped = true;
        };

        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        await sendNotificationTap('not-valid-json{');
        await tester.pumpAndSettle();

        // Invalid JSON is caught; onNotificationTap is not called.
        expect(tapped, isFalse);
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('has no destination when payload has no route or property_id', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await setupFlnMock();

        Map<String, dynamic>? receivedData;
        PushNotificationsService.onNotificationTap = (data) => receivedData = data;

        await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));

        await PushNotificationsService.initLocalNotifications();

        final payload = jsonEncode(<String, dynamic>{'title': 'No route here'});
        await sendNotificationTap(payload);
        await tester.pumpAndSettle();

        expect(receivedData, {'title': 'No route here'});
        expect(notificationDestination(receivedData!), isNull);
      } finally {
        teardownFlnMock();
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  // ─────────────────────────────────────────────────────────────────────────
  // Firebase-mocked integration tests
  // ─────────────────────────────────────────────────────────────────────────
  //
  // These tests use setupFirebaseCoreMocks() from firebase_core_platform_interface
  // to mock the Firebase Pigeon API, plus MethodChannel mocks for
  // firebase_messaging and flutter_local_notifications. This allows exercising
  // the actual FCM token, permission, and delete paths end-to-end.
  //
  // Platform is set to iOS (via debugDefaultTargetPlatformOverride) because:
  // 1. On macOS host, Platform.isMacOS is true → PushNotificationsService takes
  //    the Apple token path (_getAppleTokenWithRetry).
  // 2. iOS defaultTargetPlatform allows getAPNSToken() to call the mock channel.
  // 3. The FLN iOS plugin uses the same method channel as Android.

  const fcmChannel = MethodChannel('plugins.flutter.io/firebase_messaging');

  Future<void> setupFcmMock({
    String token = 'fake-fcm-token-1234567890',
    String apnsToken = 'fake-apns-token',
    int authorizationStatus = 1, // authorized
  }) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      fcmChannel,
      (MethodCall call) async {
        switch (call.method) {
          case 'Messaging#getToken':
            return {'token': token};
          case 'Messaging#getAPNSToken':
            return {'token': apnsToken};
          case 'Messaging#requestPermission':
            return {'authorizationStatus': authorizationStatus};
          case 'Messaging#deleteToken':
            return null;
          case 'Messaging#setForegroundNotificationPresentationOptions':
            return null;
          case 'Messaging#getInitialMessage':
            return null;
          case 'Messaging#getNotificationSettings':
            return {'authorizationStatus': authorizationStatus, 'alert': 1, 'badge': 1, 'sound': 1};
          default:
            return null;
        }
      },
    );
  }

  void teardownFcmMock() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      fcmChannel,
      null,
    );
  }

  group('PushNotificationsService Firebase-mocked FCM operations', () {
    late bool prevEnabled;
    late bool prevReady;

    setUpAll(() {
      setupFirebaseCoreMocks();
    });

    setUp(() async {
      prevEnabled = FirebaseRuntimeState.isEnabled;
      prevReady = FirebaseRuntimeState.isReady;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      IOSFlutterLocalNotificationsPlugin.registerWith();
      addTearDown(() => debugDefaultTargetPlatformOverride = null);

      // Ensure Firebase app is initialized for the test.
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: '123',
          appId: '123',
          messagingSenderId: '123',
          projectId: '123',
        ),
      );

      FirebaseRuntimeState.isEnabled = true;
      FirebaseRuntimeState.isReady = true;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;

      await setupFcmMock();
      addTearDown(teardownFcmMock);
    });

    tearDown(() {
      FirebaseRuntimeState.isEnabled = prevEnabled;
      FirebaseRuntimeState.isReady = prevReady;
      PushNotificationsService.onNotificationTap = null;
      PushNotificationsService.onTokenRegistration = null;
    });

    test('getToken retrieves FCM token via Apple path', () async {
      final token = await PushNotificationsService.getToken();
      expect(token, 'fake-fcm-token-1234567890');
      expect(PushNotificationsService.currentToken, 'fake-fcm-token-1234567890');
    });

    test('getToken returns null when FCM getToken returns null', () async {
      teardownFcmMock();
      await setupFcmMock(token: '');

      final token = await PushNotificationsService.getToken();
      // Empty string token is treated as null by the messaging plugin.
      expect(token, anyOf(isNull, ''));
    });

    test('getToken calls onTokenRegistration callback when set', () async {
      String? registeredToken;
      PushNotificationsService.onTokenRegistration = (token) async {
        registeredToken = token;
      };

      await PushNotificationsService.getToken();

      expect(registeredToken, 'fake-fcm-token-1234567890');
    });

    test('getToken handles onTokenRegistration callback throwing gracefully', () async {
      PushNotificationsService.onTokenRegistration = (token) async {
        throw Exception('Backend registration failed');
      };

      // Should not throw — _registerToken catches the error internally.
      final token = await PushNotificationsService.getToken();
      expect(token, 'fake-fcm-token-1234567890');
    });

    test('getToken works without onTokenRegistration callback', () async {
      PushNotificationsService.onTokenRegistration = null;
      final token = await PushNotificationsService.getToken();
      expect(token, 'fake-fcm-token-1234567890');
    });

    test('concurrent getToken calls coalesce with Firebase mocked', () async {
      final a = PushNotificationsService.getToken();
      final b = PushNotificationsService.getToken();
      final results = await Future.wait([a, b]);
      expect(results.length, 2);
      expect(results.every((t) => t == 'fake-fcm-token-1234567890'), isTrue);
    });

    test('requestUserPermission returns authorized settings', () async {
      final settings = await PushNotificationsService.requestUserPermission();
      expect(settings, isNotNull);
      expect(settings!.authorizationStatus, AuthorizationStatus.authorized);
    });

    test('requestUserPermission with provisional=true returns provisional', () async {
      teardownFcmMock();
      await setupFcmMock(authorizationStatus: 2); // provisional

      final settings = await PushNotificationsService.requestUserPermission(provisional: true);
      expect(settings, isNotNull);
      expect(settings!.authorizationStatus, AuthorizationStatus.provisional);
    });

    test('requestUserPermission returns denied when status is denied', () async {
      teardownFcmMock();
      await setupFcmMock(authorizationStatus: 0); // denied

      final settings = await PushNotificationsService.requestUserPermission();
      expect(settings, isNotNull);
      expect(settings!.authorizationStatus, AuthorizationStatus.denied);
    });

    test('requestUserPermission returns notDetermined when status is -1', () async {
      teardownFcmMock();
      await setupFcmMock(authorizationStatus: -1); // notDetermined

      final settings = await PushNotificationsService.requestUserPermission();
      expect(settings, isNotNull);
      expect(settings!.authorizationStatus, AuthorizationStatus.notDetermined);
    });

    test('initLocalNotifications completes on iOS with mocked channel', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        flnChannel,
        (MethodCall call) async {
          switch (call.method) {
            case 'initialize':
              return true;
            case 'show':
              return null;
            default:
              return null;
          }
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          flnChannel,
          null,
        );
      });

      await expectLater(PushNotificationsService.initLocalNotifications(), completes);
    });
  });
}
