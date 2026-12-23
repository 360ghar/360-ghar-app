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

  static void _capture(Uri link) {
    final labels = <String, String>{};
    for (final key in ['source', 'medium', 'campaign', 'content', 'referral']) {
      final value = link.queryParameters[key == 'referral' ? 'ref' : 'utm_$key']?.trim();
      if (value != null &&
          RegExp(r'^[a-zA-Z0-9_ .+-]{1,80}$').hasMatch(value) &&
          (value.replaceAll(RegExp(r'\D'), '').length < 8 ||
              (key == 'campaign' &&
                  RegExp(
                    r'^[A-Za-z_-]+20\d{2}-(0[1-9]|1[0-2])-(0[1-9]|[12]\d|3[01])$',
                  ).hasMatch(value)))) {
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
