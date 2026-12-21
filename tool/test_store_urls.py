"""Tests for tool/store_urls.py.

Run from the app root: python3 -m unittest discover -s tool -p 'test_store_urls.py'
"""

import unittest

from store_urls import bad_store_urls, dart_trim

GOOD = [
    "https://apps.apple.com/app/id1",
    "  https://play.google.com/store/apps/details?id=x  ",
    "https://apps.apple.com:443/app",
    "https://play.google.com/store/apps/details?id=x#reviews",
    "\ufeffhttps://apps.apple.com/app/id1",  # Dart trim removes the BOM.
]
BAD = [
    "apps.apple.com/app/id1",
    "http://apps.apple.com/app/id1",
    "https://u:p@apps.apple.com/x",
    "https://apps.apple.com:abc/app/id1",
    "https://apps.apple.com:99999/app",
    "https://apps.apple.com\t/app",
    "https://apps.\napple.com/app",
    "https://apps.apple.com/a b",
    "https://apps.apple.com/a\x7fb",
    "https://apps.apple.com/a\x85b",
    # Dart trim keeps U+001C to U+001F, so the app hides the button.
    "\x1chttps://apps.apple.com/app/id1",
    "https://apps.apple.com/app/id1\x1f",
    "\x1c",
]


class StoreUrlsTest(unittest.TestCase):
    def check(self, value):
        return bad_store_urls({"TOURS_APP_STORE_URL": value, "OTHER": "not checked"})

    def test_empty_values_are_not_errors(self):
        for value in ["", "   ", "\t\n"]:
            self.assertEqual(self.check(value), [], repr(value))

    def test_valid_urls_pass(self):
        for value in GOOD:
            self.assertEqual(self.check(value), [], repr(value))

    def test_invalid_urls_fail(self):
        for value in BAD:
            self.assertEqual(self.check(value), ["TOURS_APP_STORE_URL"], repr(value))

    def test_dart_trim_matches_dart(self):
        # Code units that Dart 3.12 String.trim() removes (probe over U+0000 to U+FFFF).
        dart = [0x9, 0xA, 0xB, 0xC, 0xD, 0x20, 0x85, 0xA0, 0x1680, *range(0x2000, 0x200B),
                0x2028, 0x2029, 0x202F, 0x205F, 0x3000, 0xFEFF]
        trimmed = [c for c in range(0x10000) if not 0xD800 <= c <= 0xDFFF and dart_trim("a" + chr(c)) == "a"]
        self.assertEqual(trimmed, dart)


if __name__ == "__main__":
    unittest.main()
