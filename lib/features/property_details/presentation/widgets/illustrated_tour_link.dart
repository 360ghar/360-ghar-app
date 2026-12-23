import 'package:flutter/material.dart';
import 'package:ghar360/core/data/models/property_model.dart';
import 'package:ghar360/core/design/app_design_extensions.dart';
import 'package:ghar360/core/design/paper/knife_icons.dart';
import 'package:ghar360/core/translations/app_localizations.dart';
import 'package:ghar360/core/utils/app_spacing.dart';
import 'package:ghar360/core/utils/tour_url.dart';
import 'package:ghar360/core/widgets/common/inline_retry_banner.dart';
import 'package:ghar360/core/widgets/paper/paper_icon.dart';
import 'package:ghar360/core/widgets/property/property_facts.dart';
import 'package:ghar360/features/property_details/presentation/controllers/property_details_controller.dart';
import 'package:url_launcher/url_launcher.dart';

// Match the source drawings in 360 Tours' showcase catalog. These two
// illustrated tours are editorial links, separate from a managed release.
const _illustrations = {
  114: (
    title: 'Godrej Air — 2BHK Apartment in Sector 85',
    locality: 'Sector 85',
    bedrooms: 2,
    area: 1135,
    plan:
        'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286211/360ghar/360ghar/seed/hc_properties/00142-godrej-air-sector-85-2bhk-apartment/floor_plan.jpg',
    image:
        'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286211/360ghar/360ghar/seed/hc_properties/00142-godrej-air-sector-85-2bhk-apartment/listing_images/living_room.jpg',
  ),
  96: (
    title: 'M3M Escala — 3BHK Apartment in Sector 67',
    locality: 'Sector 67',
    bedrooms: 3,
    area: 1685,
    plan:
        'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286209/360ghar/360ghar/seed/hc_properties/00123-m3m-escala-sector-67-3bhk-apartment/floor_plan.jpg',
    image:
        'https://res.cloudinary.com/ddbhzlzy1/image/upload/v1782286207/360ghar/360ghar/seed/hc_properties/00123-m3m-escala-sector-67-3bhk-apartment/listing_images/living_room.jpg',
  ),
};

IllustratedTourLink? illustratedTourFor(int propertyId, PropertyDetailsState detail, {Key? key}) {
  final source = _illustrations[propertyId];
  final property = detail.property;
  if (source == null ||
      detail.phase != PropertyDetailPhase.content ||
      detail.stale ||
      detail.failure != null ||
      property == null ||
      property.id != propertyId ||
      property.status != PropertyStatus.available ||
      !property.isAvailable ||
      property.tourId != null ||
      property.tourCoverPanoUrl != null ||
      property.virtualTourUrl != null ||
      property.city != 'Gurugram' ||
      property.locality != source.locality ||
      property.title != source.title ||
      property.bedrooms != source.bedrooms ||
      property.areaSqft != source.area ||
      property.floorPlanUrl != source.plan ||
      property.mainImageUrl != source.image) {
    return null;
  }
  return IllustratedTourLink._(
    key: key,
    uri: Uri.https(TourUrl.toursHost, '/showcase/$propertyId'),
  );
}

class IllustratedTourLink extends StatefulWidget {
  const IllustratedTourLink._({super.key, required this.uri});
  final Uri uri;

  @override
  State<IllustratedTourLink> createState() => _IllustratedTourLinkState();
}

class _IllustratedTourLinkState extends State<IllustratedTourLink> {
  bool _failed = false;
  bool _opening = false;

  Future<void> _open() async {
    if (!mounted || _opening) return;
    setState(() => _opening = true);
    var opened = false;
    try {
      opened = await launchUrl(widget.uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // External browsers can be unavailable on a device.
    }
    if (!mounted) return;
    setState(() {
      _failed = !opened;
      _opening = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          l10n.text('illustrated_tour_title'),
          trailing: PaperIcon(KnifeIcon.tour, size: 24, color: context.design.accent),
        ),
        Text(
          l10n.text('illustrated_tour_body'),
          style: Theme.of(
            context,
          ).textTheme.bodyLarge?.copyWith(color: context.design.textSecondary),
        ),
        const SizedBox(height: AppSpacing.md),
        if (_failed)
          InlineRetryBanner(
            identifier: 'qa.property_details.retry_illustration',
            message: l10n.text('unable_to_open_link'),
            onRetry: _open,
            isLoading: _opening,
          )
        else
          OutlinedButton(
            key: const ValueKey('qa.property_details.open_illustration'),
            onPressed: _opening ? null : _open,
            child: Text(l10n.text('illustrated_tour_action'), textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
