import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ghar360/core/translations/app_localizations.dart';
import 'package:ghar360/core/utils/app_toast.dart';
import 'package:ghar360/core/utils/best_effort.dart';
import 'package:url_launcher/url_launcher.dart';

/// Formats a phone number for dialing/WhatsApp.
///
/// Indian-number handling: a bare 10-digit number (no country code) is
/// assumed to be Indian and prefixed with `91`. Any number that already
/// carries a country code (starts with `+`, or is 11+ digits with a leading
/// `91`/`0`) is passed through unchanged so international users and numbers
/// with extensions are not misformatted.
String dialablePhoneDigits(String? raw) {
  if (raw == null || raw.trim().isEmpty) return '';
  final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return '';

  // Already has an explicit `+` country code: keep the original (preserves
  // extensions and international formatting). Strip extension digits (ext/x/#)
  // so they don't corrupt the dial/WhatsApp target.
  if (raw.trim().startsWith('+')) {
    final baseNumber = raw.trim().split(RegExp(r'(?:ext\.?|x|#)\s*', caseSensitive: false)).first;
    return baseNumber.replaceAll(RegExp(r'[^0-9]'), '');
  }

  String d = digits.replaceFirst(RegExp(r'^0+'), '');

  // Leading 91 with 12 digits total: already an Indian international form.
  if (d.startsWith('91') && d.length == 12) {
    return d;
  }

  // Exactly 10 digits with no country code: assume Indian, prefix 91.
  if (d.length == 10) {
    return '91$d';
  }

  // Anything longer than 10 digits that isn't a recognised Indian form is
  // treated as international; pass it through unchanged so we don't mangle it.
  return d;
}

/// Opens the phone dialer for [rawNumber]. Tries the external app, the platform default,
/// `telprompt:` on iOS and a plain `tel:` before it shows an error toast.
Future<void> launchDialer(BuildContext context, String? rawNumber) async {
  final formatted = dialablePhoneDigits(rawNumber);
  if (formatted.isEmpty) {
    AppToast.warning(
      context.l10n.text('unavailable'),
      context.l10n.text('agent_contact_unavailable'),
    );
    return;
  }
  final telUri = Uri(scheme: 'tel', path: '+$formatted');

  // Each launcher variant is best-effort; the last one surfaces the toast.
  Future<bool> tryLaunch(
    Uri uri,
    String label, {
    LaunchMode mode = LaunchMode.platformDefault,
  }) async {
    var ok = false;
    await BestEffort.runAsync(() async {
      ok = await launchUrl(uri, mode: mode);
    }, label: label);
    return ok;
  }

  var launched = await tryLaunch(telUri, 'dialer-external', mode: LaunchMode.externalApplication);
  if (launched) return;

  launched = await tryLaunch(telUri, 'dialer-platform-default');
  if (launched) return;

  if (defaultTargetPlatform == TargetPlatform.iOS) {
    final telPromptUri = Uri(scheme: 'telprompt', path: '+$formatted');
    launched = await tryLaunch(telPromptUri, 'dialer-telprompt');
    if (launched) return;
  }

  final plainTelUri = Uri(scheme: 'tel', path: formatted);
  launched = await tryLaunch(plainTelUri, 'dialer-plain-tel');
  if (launched) return;

  if (!context.mounted) return;
  AppToast.error(
    context.l10n.text('action_failed'),
    context.l10n.text('could_not_open_phone_dialer'),
  );
}

/// Opens a WhatsApp chat with [rawNumber], or shows an error toast.
Future<void> launchWhatsApp(BuildContext context, String? rawNumber) async {
  final formatted = dialablePhoneDigits(rawNumber);
  if (formatted.isEmpty) {
    AppToast.warning(
      context.l10n.text('unavailable'),
      context.l10n.text('agent_contact_unavailable'),
    );
    return;
  }
  final uri = Uri.parse('https://wa.me/$formatted');
  final ok = await canLaunchUrl(uri);
  if (!ok) {
    if (!context.mounted) return;
    AppToast.error(
      context.l10n.text('action_failed'),
      context.l10n.text('could_not_open_whatsapp'),
    );
    return;
  }
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
