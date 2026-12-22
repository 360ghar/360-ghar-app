"""Check the 360 Tours store URLs of a dart-define payload before a build.

A store URL that is set must be an https URL with a host, a valid port, no user
info and no whitespace or control character. The app shows a store button only
for such a value (`TourUrl.validate` in lib/core/utils/tour_url.dart and
`ToursAppLink.storeUri` in lib/core/utils/tours_app_link.dart). An empty value
hides the button and is not an error.

The callers run `python3 - <<'PY'` from the app root and import this file:
.github/workflows/build.yml, .github/workflows/release-ios.yml and
netlify-build.sh. Keep the rules here only.

Test: python3 -m unittest discover -s tool -p 'test_store_urls.py'
"""

import unicodedata
from urllib.parse import urlsplit

# The characters that Dart `String.trim()` removes: Unicode White_Space and the
# BOM. Python `str.strip()` is different: it also removes U+001C to U+001F and
# keeps U+FEFF.
DART_TRIM = (
    "\t\n\v\f\r \x85\xa0\u1680"
    + "".join(chr(c) for c in range(0x2000, 0x200B))
    + "\u2028\u2029\u202f\u205f\u3000\ufeff"
)


def dart_trim(value):
    """The value with the characters that Dart `String.trim()` removes taken off both ends."""
    return value.strip(DART_TRIM)


def is_https_store_url(value):
    """True when the trimmed value is an https URL with a host, a valid port and no user info."""
    candidate = dart_trim(value)
    # urlsplit drops tabs and newlines that Dart keeps (percent-encoded), so
    # reject whitespace and control characters first.
    if any(c.isspace() or unicodedata.category(c) == "Cc" for c in candidate):
        return False
    try:
        u = urlsplit(candidate)
        # u.port raises ValueError for a port that is not a number from 0 to
        # 65535. Dart rejects such a port too.
        _ = u.port
        return u.scheme.lower() == "https" and bool(u.hostname) and u.username is None and u.password is None
    except ValueError:
        return False


def bad_store_urls(payload):
    """The *_STORE_URL keys of the payload whose value is set but is not a valid store URL."""
    return [
        k
        for k in payload
        if k.endswith("_STORE_URL") and dart_trim(payload[k]) and not is_https_store_url(payload[k])
    ]
