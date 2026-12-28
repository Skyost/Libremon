import 'dart:ui';

import 'package:libremon/src/field/ground_light.dart';

/// Orthographic map projection. Upright sprites use [scale] on both axes,
/// while the ground is foreshortened by [verticalScale].
final class Projection {
  /// [origin] is the screen position of the map's top left corner.
  const Projection(this.origin, this.scale, this.verticalScale)
    : assert(scale > 0 && scale < double.infinity, 'Scale must be finite and positive'),
      assert(verticalScale > 0 && verticalScale < double.infinity, 'Vertical scale must be finite and positive');

  /// Map origin in logical pixels.
  final Offset origin;

  /// Scale for horizontal distances and upright sprites.
  final double scale;

  /// Scale for vertical distances on the ground.
  final double verticalScale;

  /// Projects a point measured in source pixels.
  Offset screen(double x, double y) => Offset(origin.dx + x * scale, origin.dy + y * verticalScale);

  /// Converts a screen position to map pixels.
  Offset world(Offset point) => Offset((point.dx - origin.dx) / scale, (point.dy - origin.dy) / verticalScale);

  /// Projects a rectangle on the ground.
  Rect surface(double x, double y, double width, double height) => screen(x, y) & Size(width * scale, height * verticalScale);

  /// Unclipped bounds so adjacent maps can participate in the same frame.
  Rect visibleWorld(Size viewport) => world(Offset.zero) & Size(viewport.width / scale, viewport.height / verticalScale);
}

/// Immutable inputs shared by all passes after camera motion is resolved.
final class FrameView {
  /// The animation clock can advance independently of the solar clock.
  FrameView({
    required this.viewport,
    required this.projection,
    required this.focus,
    required this.time,
    required this.hour,
    required this.daylight,
  }) : sunlight = GroundLight(hour),
       visibleWorld = projection.visibleWorld(viewport);

  /// Logical screen dimensions before physical pixel scaling.
  final Size viewport;

  /// Conversion between map pixels and logical screen pixels.
  final Projection projection;

  /// Unclipped visible map rectangle.
  final Rect visibleWorld;

  /// Point of interest in logical screen pixels.
  final Offset focus;

  /// Time for animated effects, in seconds.
  final double time;

  /// Solar hour, including fractional hours.
  final double hour;

  /// Daylight factor supplied by the environment.
  final double daylight;

  /// Solar direction for contact shadows.
  final GroundLight sunlight;
}
