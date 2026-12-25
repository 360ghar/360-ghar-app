// Own file: the handler needs a Firebase core that starts with no app, and an app created by
// another suite with other options would make it stop at `duplicate-app`.

import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/firebase/firebase_initializer.dart';

class _EmptyFirebaseCore extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [];
  @override
  Future<CoreInitializeResponse> initializeApp(String appName, CoreFirebaseOptions options) async =>
      CoreInitializeResponse(name: appName, options: options, pluginConstants: {});
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<Object?> shown;

  setUpAll(() => TestFirebaseCoreHostApi.setUp(_EmptyFirebaseCore()));
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    shown = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'show') shown.add(call.arguments);
      return call.method == 'initialize' ? true : null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('a push with a notification block is left to the system', () async {
    await firebaseMessagingBackgroundHandler(
      const RemoteMessage(
        notification: RemoteNotification(title: 'Visit confirmed', body: 'Tomorrow'),
        data: {'title': 'Visit confirmed'},
      ),
    );
    expect(shown, isEmpty);
  });

  for (final prefix in ['', 'notification_']) {
    test('a data-only push with ${prefix}title is shown once', () async {
      await firebaseMessagingBackgroundHandler(
        RemoteMessage(data: {'${prefix}title': 'Data title', '${prefix}body': 'Data body'}),
      );
      expect(shown.single, containsPair('title', 'Data title'));
      expect(shown.single, containsPair('body', 'Data body'));
    });
  }
}
