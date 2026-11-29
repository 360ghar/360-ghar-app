import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/utils/phone_launcher.dart';

void main() {
  group('dialablePhoneDigits', () {
    test('adds 91 to a bare 10-digit number', () {
      expect(dialablePhoneDigits('98100 00000'), '919810000000');
      expect(dialablePhoneDigits('09810000000'), '919810000000');
    });

    test('keeps an Indian number that already has 91', () {
      expect(dialablePhoneDigits('919810000000'), '919810000000');
    });

    test('keeps a + number and drops its extension', () {
      expect(dialablePhoneDigits('+91 98100 00000'), '919810000000');
      expect(dialablePhoneDigits('+1 415 555 0100 ext 22'), '14155550100');
    });

    test('returns empty for no digits', () {
      expect(dialablePhoneDigits(null), '');
      expect(dialablePhoneDigits('  '), '');
      expect(dialablePhoneDigits('n/a'), '');
    });
  });
}
