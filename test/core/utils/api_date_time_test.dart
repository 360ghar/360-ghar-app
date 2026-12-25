import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/utils/api_date_time.dart';

void main() {
  group('api_date_time helpers', () {
    test('formats date-only values without shifting calendar day', () {
      expect(formatDateOnlyForApi(DateTime(2026, 3, 12, 23, 59)), '2026-03-12');
    });
  });
}
