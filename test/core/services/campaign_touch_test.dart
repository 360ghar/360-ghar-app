import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/campaign_touch.dart';
import '../../helpers/seeded_cases.dart';

void main() {
  tearDown(CampaignTouch.clear);
  test('reserve, retry, acknowledge and respect account changes', () {
    CampaignTouch.capture(Uri.parse('https://example.org/?utm_campaign=launch-2026-12-23'));
    final first = CampaignTouch.reserve();
    expect(first['campaign'], 'launch-2026-12-23');
    expect(CampaignTouch.reserve(), isEmpty);
    CampaignTouch.release(first);
    expect(CampaignTouch.reserve(), first);
    CampaignTouch.acknowledge(first);
    expect(CampaignTouch.reserve(), isEmpty);
    CampaignTouch.capture(Uri.parse('https://example.org/?ref=98765-43210'));
    final second = CampaignTouch.reserve();
    expect(second, {'source': 'Deep link'});
    CampaignTouch.release(first);
    expect(CampaignTouch.reserve(), isEmpty);
    CampaignTouch.clear();
    CampaignTouch.release(second);
    expect(CampaignTouch.reserve(), isEmpty);
  });
  test('retains campaign slugs but discards prose and short phone numbers', () {
    CampaignTouch.capture(
      Uri.parse(
        'https://example.org/view/42?utm_source=web_ad&ref=555-1234&utm_content=Alice+Smith+needs+a+room&utm_campaign=winter-2026-02-31',
      ),
    );
    final labels = CampaignTouch.reserve();
    expect(labels['source'], 'web_ad');
    expect(labels.containsKey('referral'), isFalse);
    expect(labels.containsKey('content'), isFalse);
    expect(labels.containsKey('campaign'), isFalse);
  });
  test('accepts campaign slugs and calendar suffixes within the privacy policy', () {
    for (final slug in ['winter-sale', 'winter-2028-02-29']) {
      CampaignTouch.capture(
        Uri.parse('https://example.org/?utm_source=organic&utm_campaign=$slug&ref=invite-1234567'),
      );
      expect(CampaignTouch.reserve(), {'source': 'organic', 'campaign': slug});
      CampaignTouch.clear();
    }
  });

  test('a touch is reserved once at a time and only its own reply can settle it', () async {
    await forSeededCases((random) async {
      CampaignTouch.clear();
      Map<String, String>? pending;
      var reserved = false;
      final handedOut = <Map<String, String>>[];
      for (var step = 0; step < 25; step++) {
        final old = handedOut.isEmpty ? null : handedOut[random.nextInt(handedOut.length)];
        switch (random.nextInt(5)) {
          case 0:
            final slug = 'c${String.fromCharCode(97 + random.nextInt(26))}';
            CampaignTouch.capture(Uri.parse('https://example.org/?utm_campaign=$slug'));
            pending = {'source': 'Deep link', 'campaign': slug};
            reserved = false;
          case 1:
            final tags = CampaignTouch.reserve();
            expect(tags, reserved || pending == null ? isEmpty : pending);
            if (tags.isNotEmpty) {
              handedOut.add(pending = tags);
              reserved = true;
            }
          case 2 when old != null:
            CampaignTouch.acknowledge(old);
            if (identical(old, pending)) (pending, reserved) = (null, false);
          case 3 when old != null:
            CampaignTouch.release(old);
            if (identical(old, pending)) reserved = false;
          case 4 when random.nextInt(4) == 0:
            // Sign-out: a late reply of the old account must not touch the next capture.
            CampaignTouch.clear();
            (pending, reserved) = (null, false);
        }
      }
    }, count: 300);
  });
  test('no captured label carries prose, contact data or a long number', () async {
    await forSeededCases((random) async {
      const alphabet = r'ab_-0123456789 @.+%/';
      String text() => [
        for (var i = random.nextInt(24); i > 0; i--) alphabet[random.nextInt(alphabet.length)],
      ].join();
      final values = {
        for (final key in ['utm_source', 'utm_medium', 'utm_campaign', 'utm_content', 'ref'])
          key: random.nextBool() ? text() : 'x${text()}',
        'token': 'secret',
      };
      CampaignTouch.capture(Uri.https('example.org', '/', values));
      final labels = CampaignTouch.reserve();
      expect(labels['source'], isNotNull);
      for (final MapEntry(:key, :value) in labels.entries) {
        expect(key, isIn(['source', 'medium', 'campaign', 'content', 'referral']));
        if (key == 'source' && value == 'Deep link') continue;
        expect(value, matches(RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,63}$')));
        final digits = value.replaceAll(RegExp(r'\D'), '').length;
        expect(digits < 7 || (key == 'campaign' && digits == 8), isTrue, reason: '$key=$value');
      }
    }, count: 2000);
  });
  test('a malformed link never throws into navigation', () {
    CampaignTouch.capture(Uri.parse('https://example.org/?utm_source=%FF%FE'));
  });
}
