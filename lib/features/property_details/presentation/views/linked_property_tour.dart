import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ghar360/core/providers/network_providers.dart';
import 'package:ghar360/core/routes/route_policy.dart';
import 'package:ghar360/core/storage/app_database.dart';
import 'package:ghar360/core/utils/tour_url.dart';
import 'package:ghar360/features/property_details/presentation/controllers/property_details_controller.dart';
import 'package:ghar360/features/property_details/presentation/views/property_details_view.dart';
import 'package:ghar360/features/tour/presentation/views/tour_view.dart';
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
  late final StorageScope _scope;
  String? _failedDestination;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    _scope = ref.read(storageScopeProvider);
    final provider = propertyDetailsProvider(widget.propertyId);
    if (!ref.exists(provider)) {
      _listenForDetail();
      return;
    }
    // Another page may still hold a successful result or an in-flight
    // request. Rebuild the provider after mount so neither can auto-open.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(_scope, ref.read(storageScopeProvider))) return;
      ref.invalidate(provider);
      _listenForDetail();
    });
  }

  void _listenForDetail() {
    final provider = propertyDetailsProvider(widget.propertyId);
    var consumed = false;
    ref.listenManual(provider, (_, state) {
      // A cached detail can briefly precede the refresh on cold launch.
      if (consumed || state.busy || (state.stale && state.failure == null)) return;
      consumed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _open(state);
      });
    }, fireImmediately: true);
  }

  // Apply the same checks on retry as on first open. The listing may have
  // changed or the tour may have been withdrawn while playback was failing.
  String? _destination(PropertyDetailsState state) {
    final property = state.property;
    if (state.phase != PropertyDetailPhase.content ||
        state.failure != null ||
        state.stale ||
        property == null ||
        property.id != widget.propertyId ||
        !RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(property.tourId ?? '')) {
      return null;
    }
    final url = property.galleryTourUrl;
    // External tours remain available by explicit tap in the property gallery.
    if (url == null || !TourUrl.isToursHost(url)) return null;
    final uri = Uri.parse(url);
    if (uri.hasQuery || uri.hasFragment) return null;
    return tourRouteLocation(url);
  }

  Future<void> _open(PropertyDetailsState state) async {
    if (!mounted ||
        _opening ||
        ModalRoute.isCurrentOf(context) != true ||
        !identical(_scope, ref.read(storageScopeProvider)) ||
        !identical(state, ref.read(propertyDetailsProvider(widget.propertyId)))) {
      return;
    }
    final destination = _destination(state);
    if (destination == null) return;
    _opening = true;
    final result = await context.push<TourViewResult>(
      destination,
      extra: const {'popOnLoadError': true},
    );
    _opening = false;
    if (!mounted || !identical(_scope, ref.read(storageScopeProvider))) return;
    final current = ref.read(propertyDetailsProvider(widget.propertyId));
    if (_destination(current) != destination) return;
    setState(() {
      _failedDestination = result == TourViewResult.loadFailed ? destination : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(propertyDetailsProvider(widget.propertyId));
    final canRetry =
        identical(_scope, ref.watch(storageScopeProvider)) &&
        _failedDestination != null &&
        _failedDestination == _destination(state);
    return PropertyDetailsView(
      propertyId: widget.propertyId,
      onRetryTour: canRetry ? () => _open(state) : null,
    );
  }
}
