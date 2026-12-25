import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:ghar360/core/design/app_design_extensions.dart';
import 'package:ghar360/core/widgets/paper/sheet_sliver.dart';

/// A strip of card stock with a hand-cut leading edge: the top of a bottom
/// bar. The edge shows in the edge tone 1.5 px proud, so the card's thickness
/// reads; no blur, no rule.
///
/// Pad the [child] by [cut] on top.
class PaperStrip extends StatelessWidget {
  const PaperStrip({super.key, required this.seed, required this.child});

  /// Depth of the hand-cut edge.
  static const double cut = 10;

  final String seed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final design = context.design;
    return RepaintBoundary(
      child: CustomPaint(
        painter: _StripPainter(seed: seed, sheet: design.surface, edge: design.sheetLip),
        child: child,
      ),
    );
  }
}

class _StripPainter extends CustomPainter {
  const _StripPainter({required this.seed, required this.sheet, required this.edge});

  final String seed;
  final Color sheet;
  final Color edge;

  @override
  void paint(Canvas canvas, Size size) {
    paintPaperLip(
      canvas,
      size,
      seed,
      sheet: sheet,
      edge: edge,
      lip: PaperStrip.cut,
      segments: math.max(6, (size.width / 32).round()),
    );
  }

  @override
  bool shouldRepaint(_StripPainter old) =>
      old.seed != seed || old.sheet != sheet || old.edge != edge;
}
