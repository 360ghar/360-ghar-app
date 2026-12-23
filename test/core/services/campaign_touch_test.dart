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
}
