import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ghar360/core/translations/app_localizations.dart';
import 'package:ghar360/core/utils/app_toast.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens driving directions to a point in an external maps app.
///
/// iOS tries Google Maps, then Apple Maps; Android tries a `geo:` intent. Every platform ends
/// with the Google Maps web URL, and a warning toast shows when nothing opens.
Future<void> openDirections(
  BuildContext context, {
  required double latitude,
  required double longitude,
  required String label,
}) async {
  final encodedLabel = Uri.encodeComponent(label);

  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    final googleMapsApp = Uri.parse(
      'comgooglemaps://?daddr=$latitude,$longitude&directionsmode=driving',
    );
    if (await canLaunchUrl(googleMapsApp)) {
      await launchUrl(googleMapsApp, mode: LaunchMode.externalApplication);
      return;
    }

    final appleMaps = Uri.parse('maps://?daddr=$latitude,$longitude&dirflg=d&q=$encodedLabel');
    if (await canLaunchUrl(appleMaps)) {
      await launchUrl(appleMaps, mode: LaunchMode.externalApplication);
      return;
    }
  } else if (!kIsWeb) {
    final geoUri = Uri.parse('geo:$latitude,$longitude?q=$latitude,$longitude($encodedLabel)');
    if (await _tryLaunch(geoUri)) return;
  }

  final webUri = Uri.parse(
    'https://www.google.com/maps/dir/?api=1'
    '&destination=$latitude,$longitude&travelmode=driving',
  );
  if (await _tryLaunch(webUri) || !context.mounted) return;
  AppToast.warning(
    context.l10n.text('unable_to_open_maps'),
    context.l10n.text('check_device_settings'),
  );
}

Future<bool> _tryLaunch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('Maps launcher failed: ${e.runtimeType}');
    return false;
  }
}
