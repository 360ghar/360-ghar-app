import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ghar360/core/providers/network_providers.dart';
import 'package:ghar360/core/routes/route_policy.dart';
import 'package:ghar360/core/utils/tour_url.dart';
import 'package:ghar360/features/property_details/presentation/controllers/property_details_controller.dart';
import 'package:ghar360/features/property_details/presentation/views/property_details_view.dart';
import 'package:go_router/go_router.dart';

/// Resolve the site's virtual-tour link from the requested property's fresh
/// detail. The property stays underneath the viewer for Back and load errors.
class LinkedPropertyTour extends ConsumerStatefulWidget {
  const LinkedPropertyTour({super.key, required this.propertyId});
  final int propertyId;

  @override
  ConsumerState<LinkedPropertyTour> createState() => _LinkedPropertyTourState();
}

class _LinkedPropertyTourState extends ConsumerState<LinkedPropertyTour> {
  @override
  void initState() {
    super.initState();
    final scope = ref.read(storageScopeProvider);
    final id = widget.propertyId;
    final provider = propertyDetailsProvider(id);
    var consumed = false;
    ref.listenManual(provider, (_, state) {
      // A cached detail can briefly precede the refresh on cold launch.
      if (consumed || state.busy || (state.stale && state.failure == null)) return;
      consumed = true;
      final property = state.property;
      if (state.phase != PropertyDetailPhase.content ||
          state.failure != null ||
          property == null ||
          property.id != id ||
          !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(property.tourId ?? '')) {
        return;
      }
      final url = property.galleryTourUrl;
      // Auto-open only a canonical, linked first-party release. External
      // tours remain available by explicit tap in the property gallery.
      if (url == null || !TourUrl.isToursHost(url)) return;
      final uri = Uri.parse(url);
      if (uri.hasQuery || uri.hasFragment) return;
      final destination = tourRouteLocation(url);
      if (destination == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            ModalRoute.isCurrentOf(context) != true ||
            !identical(scope, ref.read(storageScopeProvider)) ||
            !identical(state, ref.read(provider))) {
          return;
        }
        context.push(destination, extra: const {'popOnLoadError': true});
      });
    }, fireImmediately: true);
  }

  @override
  Widget build(BuildContext context) => PropertyDetailsView(propertyId: widget.propertyId);
}
