import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/data/models/property_model.dart';
import 'package:ghar360/core/presentation/property_labels.dart';
import 'package:ghar360/core/translations/app_messages.dart';
import 'package:ghar360/features/explore/presentation/controllers/explore_property_markers.dart';
import '../../helpers/provider_test_app.dart';
import '../../helpers/seeded_cases.dart';

PropertyModel _home({
  double price = 8500000,
  double? area,
  int? floor,
  int? total,
  int? age,
  double? km,
  List<String>? features,
}) => PropertyModel(
  id: 1,
  title: 'Home',
  basePrice: price,
  purpose: PropertyPurpose.buy,
  areaSqft: area,
  floorNumber: floor,
  totalFloors: total,
  ageOfProperty: age,
  distanceKm: km,
  features: features,
  isAvailable: true,
  viewCount: 0,
  likeCount: 0,
  interestCount: 0,
);

void main() {
  Future<List<String>> labels(WidgetTester tester, Locale locale, PropertyModel home) async {
    late List<String> out;
    await tester.pumpProviderApp(
      Builder(
        builder: (context) {
          out = [
            home.localizedPrice(context),
            home.localizedArea(context),
            home.localizedFloor(context),
            home.localizedAge(context),
            home.localizedDistance(context),
          ];
          return const SizedBox();
        },
      ),
      locale: locale,
    );
    return out;
  }

  testWidgets('English labels, Indian grouping, no stray zeros', (tester) async {
    expect(
      await labels(
        tester,
        const Locale('en', 'US'),
        _home(area: 1450, floor: 4, total: 12, age: 5, km: 4.8),
      ),
      ['₹85 L', '1,450 sq ft', 'Floor 4/12', '5 years old', '4.8 km away'],
    );
    expect(await labels(tester, const Locale('en', 'US'), _home(floor: 3, age: 0, km: 0.3)), [
      '₹85 L',
      '',
      'Floor 3',
      'New construction',
      '300 m away',
    ]);
    expect((await labels(tester, const Locale('en', 'US'), _home(age: 1)))[3], '1 year old');
    expect(await labels(tester, const Locale('en', 'US'), _home()), ['₹85 L', '', '', '', '']);
  });

  testWidgets('a listing price is within half a lakh of the real one', (tester) async {
    Future<String> shown(double price) async =>
        (await labels(tester, const Locale('en', 'US'), _home(price: price))).first;
    expect(await shown(48500000), '₹4.85 Cr');
    expect(await shown(21500000), '₹2.15 Cr');
    await forSeededCases(count: 20, (random) async {
      // 1 lakh to 50 crore, in steps of 1,000.
      final price = (100 + random.nextInt(499900)) * 1000.0;
      final text = await shown(price);
      final [amount, unit] = text.substring(1).split(' ');
      final read = double.parse(amount) * (unit == 'Cr' ? 10000000 : 100000);
      expect((read - price).abs(), lessThanOrEqualTo(50000.01), reason: '$price shows $text');
      expect(const ExplorePropertyMarkers().deriveMarkerLabel(_home(price: price)), text);
    });
  });

  testWidgets('the price follows the purpose and is empty when the backend sent none', (
    tester,
  ) async {
    PropertyModel listing(PropertyPurpose purpose, {double? rent, double? night}) => PropertyModel(
      id: 1,
      title: 'Home',
      basePrice: 8500000,
      purpose: purpose,
      monthlyRent: rent,
      nightlyRate: night,
      isAvailable: true,
      viewCount: 0,
      likeCount: 0,
      interestCount: 0,
    );
    const en = Locale('en', 'US');
    expect((await labels(tester, en, listing(PropertyPurpose.rent, rent: 45000)))[0], '₹45,000');
    expect(
      (await labels(tester, en, listing(PropertyPurpose.shortStay, night: 3500)))[0],
      '₹3,500',
    );
    // No fallback to base_price: a rent listing with no monthly_rent shows no price.
    expect((await labels(tester, en, listing(PropertyPurpose.rent)))[0], isEmpty);
    expect((await labels(tester, en, listing(PropertyPurpose.shortStay)))[0], isEmpty);
  });

  testWidgets('Hindi labels carry Hindi units', (tester) async {
    expect(
      await labels(
        tester,
        const Locale('hi', 'IN'),
        _home(area: 1450, floor: 4, total: 12, age: 5, km: 4.8),
      ),
      ['₹85 लाख', '1,450 वर्ग फीट', 'मंज़िल 4/12', '5 साल पुराना', '4.8 कि.मी. दूर'],
    );
  });

  testWidgets('highlights keep known feature keys as labels and drop internal metadata', (
    tester,
  ) async {
    Future<List<String>> highlights(Locale locale, List<String>? features) async {
      late List<String> out;
      await tester.pumpProviderApp(
        Builder(
          builder: (context) {
            out = _home(features: features).localizedHighlights(context);
            return const SizedBox();
          },
        ),
        locale: locale,
      );
      return out;
    }

    // The exact array prod sends for property 182.
    const prod = [
      'amenities',
      'facing',
      'listing_bucket',
      'rera_registered',
      'slug',
      'society_name',
      'vastu_compliant',
    ];
    // Random key arrays in both languages: a highlight is a catalog label, never a raw key.
    await forSeededCases((random) async {
      final locale = random.nextBool() ? const Locale('en', 'US') : const Locale('hi', 'IN');
      final messages = appMessages['${locale.languageCode}_${locale.countryCode}']!;
      final known = messages.keys.where((key) => key.startsWith('feature_')).toList();
      final features = [
        for (var i = random.nextInt(6); i > 0; i--)
          switch (random.nextInt(3)) {
            0 => prod[random.nextInt(prod.length)],
            1 =>
              ' ${known[random.nextInt(known.length)].substring(8).replaceAll('_', ' ')}'
                  .toUpperCase(),
            _ => 'x_${random.nextInt(100)}',
          },
      ];
      final shown = await highlights(locale, features);
      expect(messages.values.toSet().containsAll(shown), isTrue, reason: '$features');
      expect(shown.length, lessThanOrEqualTo(features.length));
    }, count: 60);
    const en = Locale('en', 'US');
    expect(await highlights(en, prod), ['RERA registered', 'Vastu compliant']);
    expect(await highlights(en, ['gym', 'Power Backup', 'slug', 'pool']), [
      'Gym',
      'Power backup',
      'Swimming pool',
    ]);
    expect(await highlights(en, ['amenities', 'facing', 'slug', 'society_name']), isEmpty);
    expect(await highlights(en, const []), isEmpty);
    expect(await highlights(en, null), isEmpty);
    expect(await highlights(const Locale('hi', 'IN'), ['pool', 'slug']), ['स्विमिंग पूल']);
  });
}
