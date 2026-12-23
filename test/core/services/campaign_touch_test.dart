import 'package:flutter_test/flutter_test.dart';
import 'package:ghar360/core/campaign_touch.dart';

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
}
