/// Carries only campaign labels from a recognized content link into the
/// next authenticated event. Never persist links or authentication parameters.
abstract final class CampaignTouch {
  static Map<String, String>? _pending;
  static DateTime? _expires;
  static bool _reserved = false;

  static void capture(Uri link) {
    try {
      _capture(link);
    } on FormatException {
      // A malformed query must never block navigation.
    } on ArgumentError {
      // Invalid percent escapes are not campaign labels.
    }
  }

  static bool _datedCampaign(String value) {
    final date = RegExp(r'^[A-Za-z_-]+(20\d{2}-\d{2}-\d{2})$').firstMatch(value)?.group(1);
    return date != null &&
        DateTime.tryParse('${date}T00:00:00Z')?.toIso8601String().substring(0, 10) == date;
  }

  static void _capture(Uri link) {
    final labels = <String, String>{};
    for (final key in ['source', 'medium', 'campaign', 'content', 'referral']) {
      final value = link.queryParameters[key == 'referral' ? 'ref' : 'utm_$key']?.trim();
      if (value != null &&
          RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,63}$').hasMatch(value) &&
          (value.replaceAll(RegExp(r'\D'), '').length < 7 ||
              (key == 'campaign' && _datedCampaign(value)))) {
        labels[key] = value;
      }
    }
    labels.putIfAbsent('source', () => labels.containsKey('referral') ? 'Referral' : 'Deep link');
    _reserved = false;
    _pending = labels;
    _expires = DateTime.now().add(const Duration(minutes: 30));
  }

  static void clear() {
    _reserved = false;
    _pending = null;
    _expires = null;
  }

  static void acknowledge(Map<String, String> sent) {
    if (identical(sent, _pending)) clear();
  }

  static void release(Map<String, String> tags) {
    if (identical(tags, _pending)) _reserved = false;
  }

  static Map<String, String> reserve() {
    final result = _pending;
    if (_expires?.isAfter(DateTime.now()) != true) {
      clear();
      return {};
    }
    if (_reserved || result == null) return {};
    _reserved = true;
    return result;
  }
}
