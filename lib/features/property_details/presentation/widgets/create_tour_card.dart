import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:ghar360/core/config/app_config.dart';
import 'package:ghar360/core/design/app_design_extensions.dart';
import 'package:ghar360/core/design/paper/knife_icons.dart';
import 'package:ghar360/core/translations/app_localizations.dart';
import 'package:ghar360/core/utils/app_spacing.dart';
import 'package:ghar360/core/utils/app_toast.dart';
import 'package:ghar360/core/utils/debug_logger.dart';
import 'package:ghar360/core/utils/tours_app_link.dart';
import 'package:ghar360/core/widgets/paper/paper_icon.dart';
import 'package:ghar360/core/widgets/property/property_facts.dart';
import 'package:url_launcher/url_launcher.dart';

/// The owner's entry point to capture a 360 tour of the property [propertyId].
///
/// The action opens the universal link `https://api.360ghar.com/tours/create/{propertyId}`
/// outside the app. The OS opens the 360 Tours app when it is installed, else the browser.
/// A store button shows for each store page that the configuration sets for this platform
/// ([ToursAppLink.storeLinksFor]). The caller shows this card to the property owner only.
class CreateTourCard extends StatelessWidget {
  const CreateTourCard({super.key, required this.propertyId});

  final int propertyId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final design = context.design;
    final config = AppConfig.instance;
    final stores = ToursAppLink.storeLinksFor(
      platform: defaultTargetPlatform,
      isWeb: kIsWeb,
      appStoreUrl: config.toursAppStoreUrl,
      playStoreUrl: config.toursPlayStoreUrl,
    );
    // The buttons stack at the full width, and their labels wrap, so 320 px
    // and 2x text in Hindi do not overflow.
    return Semantics(
      container: true,
      identifier: 'qa.property_details.create_tour',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            l10n.text('create_tour_title'),
            trailing: PaperIcon(KnifeIcon.tour, size: 24, color: design.accent),
          ),
          Text(
            l10n.text('create_tour_body'),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: design.textSecondary),
          ),
          const SizedBox(height: AppSpacing.md),
          FilledButton(
            key: const ValueKey('qa.property_details.create_tour.action'),
            onPressed: () => _open(context, ToursAppLink.createTourUri(propertyId: propertyId)),
            child: Text(l10n.text('create_tour_action'), textAlign: TextAlign.center),
          ),
          for (final link in stores) ...[
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton(
              key: ValueKey('qa.property_details.create_tour.${link.store.name}'),
              onPressed: () => _open(context, link.uri),
              child: Text(switch (link.store) {
                ToursStore.appStore => l10n.text('create_tour_app_store'),
                ToursStore.playStore => l10n.text('create_tour_play_store'),
              }, textAlign: TextAlign.center),
            ),
          ],
        ],
      ),
    );
  }

  /// Opens [uri] outside the app. A false result or an error shows a toast.
  ///
  /// There is no `canLaunchUrl` probe and no custom-scheme launch: the backend
  /// page at the link tries the `tours360://` scheme. The log holds only the
  /// failure type, never the URL.
  Future<void> _open(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      DebugLogger.warning('Create tour link failed: ${e.runtimeType}');
    }
    // A StatelessWidget has no `mounted`; the screen can close during the launch.
    if (opened || !context.mounted) return;
    AppToast.error(context.l10n.text('error'), context.l10n.text('unable_to_open_link'));
  }
}
