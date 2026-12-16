// Unit tests for [PropertyModel.isOwnedBy].

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/data/models/property_model.dart';

PropertyModel _listing({int? ownerId}) => PropertyModel(
  id: 100,
  ownerId: ownerId,
  title: 'Owner Home',
  basePrice: 5000000,
  isAvailable: true,
  viewCount: 0,
  likeCount: 0,
  interestCount: 0,
);

void main() {
  group('PropertyModel.isOwnedBy', () {
    test('is true when the user id is the owner id', () {
      expect(_listing(ownerId: 7).isOwnedBy(7), isTrue);
    });

    test('is false for a guest (no user id)', () {
      expect(_listing(ownerId: 7).isOwnedBy(null), isFalse);
    });

    test('is false when the listing has no owner id', () {
      expect(_listing().isOwnedBy(7), isFalse);
    });

    test('is false when both ids are null', () {
      expect(_listing().isOwnedBy(null), isFalse);
    });

    test('is false for another user', () {
      expect(_listing(ownerId: 8).isOwnedBy(7), isFalse);
    });
  });
}
