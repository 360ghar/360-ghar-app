import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/data/models/property_model.dart';
import 'package:ghar360/core/utils/share_utils.dart';
import '../../helpers/mocks.dart';

void main() {
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async {
        calls.add(call);
        return 'shared';
      },
    );
  });

  Future<Map<Object?, Object?>> shared(PropertyModel property) async {
    await ShareUtils.shareProperty(property);
    expect(calls.single.method, 'share');
    return calls.single.arguments as Map<Object?, Object?>;
  }

  test('a home without a location is shared as its title and its link', () async {
    final property = testPropertyModel(id: 55);

    expect(await shared(property), {
      'text': '${property.title}\nhttps://360ghar.com/p/55',
      'subject': '360Ghar: ${property.title}',
    });
  });

  test('a location goes between the title and the link', () async {
    final sent = await shared(
      const PropertyModel(
        id: 77,
        title: 'Beautiful House',
        basePrice: 5000000,
        city: 'Mumbai',
        locality: 'Andheri',
        isAvailable: true,
        viewCount: 0,
        likeCount: 0,
        interestCount: 0,
      ),
    );

    expect(sent['text'], 'Beautiful House\nAndheri, Mumbai\nhttps://360ghar.com/p/77');
  });

  test('a long title is cut to 79 characters and dots, and the link stays whole', () async {
    final sent = await shared(
      PropertyModel(
        id: 88,
        title: 'A' * 120,
        basePrice: 5000000,
        isAvailable: true,
        viewCount: 0,
        likeCount: 0,
        interestCount: 0,
      ),
    );

    expect(sent['text'], '${'A' * 79}...\nhttps://360ghar.com/p/88');
    expect(sent['subject'], '360Ghar: ${'A' * 79}...');
  });
}
