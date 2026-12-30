import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:ghar360/core/design/app_design_extensions.dart';
import 'package:ghar360/core/design/paper/knife_icons.dart';
import 'package:ghar360/core/design/paper/paper_art.dart';
import 'package:ghar360/core/map/map_controller.dart';
import 'package:ghar360/core/widgets/paper/paper_icon.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

/// A compact single-pin MapLibre map (OpenFreeMap Liberty vector tiles) for
/// property-detail screens.
///
/// The map allows pinch-zoom + drag, so the pin cannot simply be centred: it is
/// drawn as a Flutter [Icon] overlay whose screen position is reprojected from
/// the geo point on every camera change (and on style load). This keeps the
/// bespoke `KnifeIcon.pin` look without depending on the style's
/// sprite/glyph sheet for a custom marker image.
///
/// A map is a native view with its own style, tile and GL work, so inside a
/// scroll view it starts only when the page is scrolled near it.
class MiniMapView extends StatefulWidget {
  const MiniMapView({required this.latitude, required this.longitude, super.key, this.zoom = 15});

  final double latitude;
  final double longitude;
  final double zoom;

  @override
  State<MiniMapView> createState() => _MiniMapViewState();
}

class _MiniMapViewState extends State<MiniMapView> {
  /// How far below the screen the map starts, as a lazy list does.
  static const _lead = 250.0;

  MapLibreMapController? _controller;
  Offset? _pinPosition;
  ScrollPosition? _scroll;
  bool _near = false;

  LatLng get _point => LatLng(widget.latitude, widget.longitude);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_checkAfterFrame);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_near) return;
    _scroll?.removeListener(_startWhenNear);
    _scroll = Scrollable.maybeOf(context)?.position?..addListener(_startWhenNear);
    _near = _scroll == null;
  }

  /// Content above the map can also shrink without a scroll, so this looks after
  /// every frame until the map starts. It asks for no frames of its own.
  void _checkAfterFrame(Duration _) {
    if (_near || !mounted) return;
    _startWhenNear();
    WidgetsBinding.instance.addPostFrameCallback(_checkAfterFrame);
  }

  void _startWhenNear() {
    if (_near || !mounted) return;
    final box = context.findRenderObject()! as RenderBox;
    if (!box.hasSize) return; // Built under another page: not laid out yet.
    final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;
    if (top > _scroll!.pixels + _scroll!.viewportDimension + _lead) return;
    _scroll?.removeListener(_startWhenNear);
    setState(() => _near = true);
  }

  @override
  void dispose() {
    _scroll?.removeListener(_startWhenNear);
    _controller?.removeListener(_onCameraChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_near) return const SizedBox.expand();
    return Stack(
      children: [
        Positioned.fill(
          child: MapLibreMap(
            styleString: kLibertyStyle,
            initialCameraPosition: CameraPosition(target: _point, zoom: widget.zoom),
            // Match the previous flutter_map config: pinch-zoom + drag only.
            trackCameraPosition: true,
            rotateGesturesEnabled: false,
            tiltGesturesEnabled: false,
            // Pin is a Flutter overlay; skip package AnnotationManager init.
            annotationOrder: const [],
            annotationConsumeTapEvents: const [AnnotationType.symbol],
            // Keep attribution visible per the OSM/OpenFreeMap license.
            attributionButtonPosition: AttributionButtonPosition.bottomRight,
            onMapCreated: _onMapCreated,
            onStyleLoadedCallback: _onStyleLoaded,
          ),
        ),
        if (_pinPosition != null)
          Positioned(
            // Anchor the tip of the pin (icon bottom) on the projected point.
            left: _pinPosition!.dx - 18,
            top: _pinPosition!.dy - 36,
            child: IgnorePointer(
              // The same sindoor pin as the paper scenes: it reads on light and dark tiles.
              child: PaperIcon(KnifeIcon.pin, size: 36, color: context.design.tone(PaperTone.pin)),
            ),
          ),
      ],
    );
  }

  void _onMapCreated(MapLibreMapController controller) {
    _controller = controller;
    controller.addListener(_onCameraChanged);
  }

  void _onStyleLoaded() {
    _updatePinPosition();
  }

  void _onCameraChanged() {
    if (!mounted) return;
    _updatePinPosition();
  }

  Future<void> _updatePinPosition() async {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final screen = await controller.toScreenLocation(_point);
    if (!mounted) return;
    final next = Offset(screen.x.toDouble(), screen.y.toDouble());
    if (_pinPosition != null && (_pinPosition! - next).distanceSquared < 0.25) {
      return;
    }
    setState(() => _pinPosition = next);
  }
}
