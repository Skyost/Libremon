import 'dart:ui';

import 'package:libremon/src/rendering/surface_maps.dart';

/// Bakes decorative colour and the corresponding material mask in map pixels.
class GroundPainter {
  /// Supply [materials] when the same geometry participates in lighting.
  GroundPainter(this.canvas, {this.materials});

  /// Colour target.
  final Canvas canvas;

  /// Optional surface classification target.
  final Canvas? materials;

  /// Aliasing is disabled for source-pixel decorations.
  final brush = Paint()..isAntiAlias = false;

  /// Clips colour and material commands together, including nested clips.
  void clipped(Path path, void Function() paint) {
    canvas.save();
    materials?.save();
    try {
      canvas.clipPath(path, doAntiAlias: false);
      materials?.clipPath(path, doAntiAlias: false);
      paint();
    } finally {
      materials?.restore();
      canvas.restore();
    }
  }

  /// Records a filled or stroked material region.
  void material(Path path, SurfaceKind kind, {double? width, StrokeJoin join = StrokeJoin.round}) {
    if (materials == null) {
      return;
    }
    final pen = Paint()
      ..isAntiAlias = false
      ..color = kind.ink;
    if (width != null) {
      pen
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeJoin = join
        ..strokeCap = StrokeCap.butt;
    }
    materials!.drawPath(path, pen);
  }

  /// Fills a rectangle in packed ARGB, snapping its origin to pixels.
  void box(num x, num y, num w, num h, int color) {
    canvas.drawRect(
      Rect.fromLTWH(x.roundToDouble(), y.roundToDouble(), w.toDouble(), h.toDouble()),
      brush..color = Color(color),
    );
  }

  /// Fills an ellipse in packed ARGB.
  void oval(num x, num y, num rx, num ry, int color) {
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x.toDouble(), y.toDouble()),
        width: 2.0 * rx,
        height: 2.0 * ry,
      ),
      brush..color = Color(color),
    );
  }

  /// Draws a path in packed ARGB.
  void stroke(
    Path path,
    double width,
    int color, {
    StrokeCap cap = StrokeCap.round,
    StrokeJoin join = StrokeJoin.round,
  }) {
    brush
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = cap
      ..strokeJoin = join
      ..color = Color(color);
    canvas.drawPath(path, brush);
    brush.style = PaintingStyle.fill;
  }
}
