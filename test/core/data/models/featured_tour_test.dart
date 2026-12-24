import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/data/models/property_model.dart';
import '../../../helpers/api_fixtures.dart';

void main() {
  const host = 'https://tours.360ghar.com/embed';
  const cover = 'https://example.invalid/cover.jpg';
  PropertyModel listing(String? id, String? url) => PropertyModel.fromJson({
    ...asObject(apiFixture('properties')['detail']),
    'tour_id': id,
    'virtual_tour_url': url,
    'tour_cover_pano_url': cover,
  });
  test('each response exposes only its matching tour and omits it from snapshots', () {
    for (final id in ['A', 'B', null]) {
      final property = listing(id, id == null ? null : '$host/$id');
      expect(property.hasVirtualTour, id != null);
      expect(property.galleryCover, id == null ? null : cover);
      final cached = PropertyModel.fromJson(property.toStorableJson());
      expect(cached.galleryCover, isNull);
      expect(cached.hasVirtualTour, isFalse);
    }
  });
  test('external providers retain their URL but never inherit a tour cover', () {
    const external = 'https://kuula.co/share/mock';
    final property = listing('A', external);
    expect(property.galleryCover, isNull);
    expect(property.hasVirtualTour, isTrue);
    expect(property.toStorableJson()['virtual_tour_url'], external);
    expect(PropertyModel.fromSnapshot(property.toJson()).galleryTourUrl, external);
    expect(PropertyModel.fromSnapshot(property.toJson()).tourId, isNull);
  });
  test('bad first-party URLs and mismatched identities cannot show stale media', () {
    for (final url in [
      '$host/B',
      'https://user@tours.360ghar.com/embed/A',
      'https://tours.360ghar.com:9443/embed/A',
      'http://tours.360ghar.com/embed/A',
      'javascript:bad',
    ]) {
      final property = listing('A', url);
      expect(property.galleryCover, isNull);
      expect(property.hasVirtualTour, isFalse);
    }
    expect(listing(null, '$host/A').hasVirtualTour, isTrue);
  });
}
