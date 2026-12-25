import 'package:flutter_test/flutter_test.dart';

import 'package:ghar360/core/utils/tour_url.dart';
import '../../helpers/seeded_cases.dart';

void main() {
  group('TourUrl.validate', () {
    test('accepts https tour URLs', () {
      expect(
        TourUrl.validate('https://kuula.co/share/collection/7YYgH'),
        'https://kuula.co/share/collection/7YYgH',
      );
    });

    test('rejects javascript: scheme', () {
      expect(TourUrl.validate('javascript:alert(1)'), isNull);
    });

    test('rejects data: scheme', () {
      expect(TourUrl.validate('data:text/html,<h1>x</h1>'), isNull);
    });

    test('rejects ftp scheme', () {
      expect(TourUrl.validate('ftp://example.com/tour'), isNull);
    });

    test('rejects empty and whitespace', () {
      expect(TourUrl.validate(''), isNull);
      expect(TourUrl.validate('   '), isNull);
      expect(TourUrl.validate(null), isNull);
    });

    test('rejects URLs with embedded credentials', () {
      expect(TourUrl.validate('https://user:pass@kuula.co/share/x'), isNull);
    });
  });

  group('TourUrl.isAllowedNavigation', () {
    test('allows WebView bootstrap about: URLs', () {
      expect(TourUrl.isAllowedNavigation('about:blank'), isTrue);
      expect(TourUrl.isAllowedNavigation('about:srcdoc'), isTrue);
    });

    test('allows embed allowlist hosts and rejects javascript', () {
      expect(TourUrl.isAllowedNavigation('https://kuula.co/x'), isTrue);
      expect(TourUrl.isAllowedNavigation('javascript:alert(1)'), isFalse);
    });

    test('allows same host as allowedOriginUrl', () {
      expect(
        TourUrl.isAllowedNavigation(
          'https://tours.example.com/room/2',
          allowedOriginUrl: 'https://tours.example.com/room/1',
        ),
        isTrue,
      );
    });

    test('rejects third-party https without origin match or allowlist', () {
      expect(
        TourUrl.isAllowedNavigation(
          'https://evil.example/phish',
          allowedOriginUrl: 'https://tours.example.com/room/1',
        ),
        isFalse,
      );
      expect(TourUrl.isAllowedNavigation('https://random.site/tour'), isFalse);
    });

    test('requires matching scheme and port for an allowed origin', () {
      const origin = 'https://tours.example.com:8443/room/1';
      expect(
        TourUrl.isAllowedNavigation(
          'http://tours.example.com:8443/room/2',
          allowedOriginUrl: origin,
        ),
        isFalse,
      );
      expect(
        TourUrl.isAllowedNavigation(
          'https://tours.example.com:9443/room/2',
          allowedOriginUrl: origin,
        ),
        isFalse,
      );
      expect(
        TourUrl.isAllowedNavigation(
          'https://tours.example.com:8443/room/2',
          allowedOriginUrl: origin,
        ),
        isTrue,
      );
    });
    test('allows http-to-https upgrade on the same host with default ports', () {
      expect(
        TourUrl.isAllowedNavigation(
          'https://tours.example.com/room/2',
          allowedOriginUrl: 'http://tours.example.com/room/1',
        ),
        isTrue,
      );
      // Explicit default ports are equivalent to implicit ones.
      expect(
        TourUrl.isAllowedNavigation(
          'https://tours.example.com:443/room/2',
          allowedOriginUrl: 'http://tours.example.com:80/room/1',
        ),
        isTrue,
      );
    });
    test('blocks https-to-http downgrades and non-default-port upgrades', () {
      expect(
        TourUrl.isAllowedNavigation(
          'http://tours.example.com/room/2',
          allowedOriginUrl: 'https://tours.example.com/room/1',
        ),
        isFalse,
      );
      expect(
        TourUrl.isAllowedNavigation(
          'https://tours.example.com:8443/room/2',
          allowedOriginUrl: 'http://tours.example.com/room/1',
        ),
        isFalse,
      );
    });
  });

  group('tours host', () {
    test('toursHost is the 360 Tours web host', () {
      expect(TourUrl.toursHost, 'tours.360ghar.com');
      expect(TourUrl.embedHostAllowlist, contains(TourUrl.toursHost));
      expect(TourUrl.embedHostAllowlist, isNot(contains('360ghar.com')));
    });

    test('isAllowedEmbedHost accepts tours embed and view URLs', () {
      expect(TourUrl.isAllowedEmbedHost('https://tours.360ghar.com/embed/tour-1'), isTrue);
      expect(TourUrl.isAllowedEmbedHost('https://tours.360ghar.com/view/tour-1'), isTrue);
    });

    test('isAllowedEmbedHost rejects lookalike hosts and the bare domain', () {
      expect(TourUrl.isAllowedEmbedHost('https://tours.360ghar.com.evil.com/embed/x'), isFalse);
      expect(TourUrl.isAllowedEmbedHost('https://evil-tours.360ghar.com/embed/x'), isFalse);
      expect(TourUrl.isAllowedEmbedHost('https://360ghar.com/embed/x'), isFalse);
      expect(TourUrl.isAllowedEmbedHost('https://www.360ghar.com/x'), isFalse);
    });

    test('isAllowedNavigation allows the tours host without an origin', () {
      expect(TourUrl.isAllowedNavigation('https://tours.360ghar.com/embed/x'), isTrue);
      expect(TourUrl.isAllowedNavigation('https://tours.360ghar.com.evil.com/x'), isFalse);
    });

    test('validate returns tours URLs unchanged', () {
      const embed = 'https://tours.360ghar.com/embed/tour-1';
      const view = 'https://tours.360ghar.com/view/tour-1';
      expect(TourUrl.validate(embed), embed);
      expect(TourUrl.validate(view), view);
    });

    test('isToursHost matches the tours host and its subdomains only', () {
      expect(TourUrl.isToursHost('https://tours.360ghar.com/embed/tour-1'), isTrue);
      expect(TourUrl.isToursHost('https://TOURS.360ghar.com/view/tour-1'), isTrue);
      expect(TourUrl.isToursHost('https://beta.tours.360ghar.com/embed/x'), isTrue);
      expect(TourUrl.isToursHost('https://tours.360ghar.com.evil.com/embed/x'), isFalse);
      expect(TourUrl.isToursHost('https://evil-tours.360ghar.com/embed/x'), isFalse);
      expect(TourUrl.isToursHost('https://360ghar.com/embed/x'), isFalse);
      expect(TourUrl.isToursHost('https://kuula.co/share/x'), isFalse);
    });
  });

  group('TourUrl.usesIframeShell', () {
    test('Kuula hosts load through the iframe shell', () {
      expect(TourUrl.usesIframeShell('https://kuula.co/share/x'), isTrue);
      expect(TourUrl.usesIframeShell('https://cdn.kuula.co/x'), isTrue);
    });

    // The WebView pause script cannot reach media in a cross-origin iframe,
    // so 360 Tours URLs load as the top-level document.
    test('tours host URLs load as the top-level document', () {
      expect(TourUrl.usesIframeShell('https://tours.360ghar.com/embed/tour-1'), isFalse);
      expect(TourUrl.usesIframeShell('https://tours.360ghar.com/view/tour-1'), isFalse);
      expect(TourUrl.usesIframeShell('https://beta.tours.360ghar.com/embed/x'), isFalse);
    });

    test('hosts that are not on the allowlist load directly', () {
      expect(TourUrl.usesIframeShell('https://example.com/tour'), isFalse);
      expect(TourUrl.usesIframeShell('https://evil.com/?q=kuula.co'), isFalse);
    });
  });

  group('TourUrl.sanitizeCssColor', () {
    test('keeps hex and falls back otherwise', () {
      expect(TourUrl.sanitizeCssColor('#fff'), '#fff');
      expect(TourUrl.sanitizeCssColor('#00ff00'), '#00ff00');
      expect(TourUrl.sanitizeCssColor('red; alert(1)'), '#f0f0f0');
    });
  });

  group('TourUrl embed helpers', () {
    test('detects kuula hosts', () {
      expect(TourUrl.isKuula('https://kuula.co/share/x'), isTrue);
      expect(TourUrl.isKuula('https://cdn.kuula.co/x'), isTrue);
      expect(TourUrl.isKuula('https://evil.com/?q=kuula.co'), isFalse);
    });

    test('htmlAttributeEscape escapes quotes', () {
      final escaped = TourUrl.htmlAttributeEscape('https://x.com/"onclick=1');
      expect(escaped, contains('&quot;'));
      expect(escaped, isNot(contains('"')));
    });

    test('buildIframeEmbedHtml uses escaped src', () {
      final html = TourUrl.buildIframeEmbedHtml(
        tourUrl: 'https://kuula.co/share/x"onload=alert(1)',
      );
      expect(html, contains('&quot;'));
      expect(html, isNot(contains('src="https://kuula.co/share/x"')));
    });
  });

  test('a tour page can go only to a tour host or its own origin, never down to http', () async {
    await forSeededCases((random) async {
      T pick<T>(List<T> from) => from[random.nextInt(from.length)];
      final hosts = [
        for (final host in TourUrl.embedHostAllowlist) ...[
          host,
          'www.$host',
          'evil$host',
          '$host.evil.example',
          host.toUpperCase(),
        ],
        '360ghar.com',
        'host.example',
      ];
      Uri any() => Uri(
        scheme: pick(['http', 'https', 'https', 'ftp', 'javascript']),
        userInfo: random.nextInt(8) == 0 ? 'name:pass' : '',
        host: pick(hosts),
        port: pick([null, null, 80, 443, 8443]),
        path: '/embed/${random.nextInt(9)}',
      );
      final origin = any(), target = any();
      final url = '$target', reason = '$origin -> $target';
      final web = {'http', 'https'};
      final valid = web.contains(target.scheme) && target.userInfo.isEmpty;
      final host = target.host.toLowerCase();
      final trusted = {
        'kuula.co',
        'tours.360ghar.com',
      }.any((base) => host == base || host.endsWith('.$base'));
      final sameOrigin =
          web.contains(origin.scheme) &&
          origin.userInfo.isEmpty &&
          origin.host == target.host &&
          ((origin.scheme == target.scheme && origin.port == target.port) ||
              (origin.scheme == 'http' &&
                  origin.port == 80 &&
                  target.scheme == 'https' &&
                  target.port == 443));

      expect(TourUrl.validate(url), valid ? url : isNull, reason: reason);
      expect(TourUrl.isAllowedNavigation(url), valid && trusted, reason: reason);
      expect(
        TourUrl.isAllowedNavigation(url, allowedOriginUrl: '$origin'),
        valid && (trusted || sameOrigin),
        reason: reason,
      );
      // The pause script reaches media only in a top-level document, so our tours never use the
      // iframe shell.
      expect(TourUrl.usesIframeShell(url), trusted && !TourUrl.isToursHost(url), reason: reason);
      expect(
        TourUrl.buildIframeEmbedHtml(
          tourUrl: '$url"><script>',
          bodyBackground: pick(['red;}', '#fff']),
        ),
        allOf(isNot(contains('"><script>')), isNot(contains('red;}'))),
      );
    }, count: 3000);
  });
}
