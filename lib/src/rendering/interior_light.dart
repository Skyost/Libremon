import 'dart:ui';

import 'package:libremon/src/rendering/light.dart';

/// Light sources inside buildings: ceiling fixtures, candles and the shafts
/// that fall from high windows.
///
/// Fixtures become [Light]s for the `LightingPass`, skipped when off screen
/// or when the ten lights are taken. Shafts are painted directly.
class InteriorLight {
  /// Collects fixtures into [lights], for a view of [view] screen pixels.
  InteriorLight(this.lights, this.view, {this.maxLights = 10});

  /// The lights fixtures are added to.
  final List<Light> lights;

  /// The screen, to skip fixtures off screen.
  final Rect view;

  /// The most lights in [lights].
  final int maxLights;

  /// A fixture at screen position [at]. [flame] makes it flicker, like a
  /// candle or a hearth. Returns false when it was skipped.
  bool fixture(Offset at, double radius, double power, Color color, {bool flame = false, double emission = .31}) {
    if (lights.length >= maxLights || !view.inflate(radius * .72).contains(at)) {
      return false;
    }
    lights.add(Light(at, radius, power, color: color, pulse: flame ? Pulse.candle : Pulse.steady, emission: emission));
    return true;
  }

  /// A shaft of light from [from], [length] long and widening to [breadth],
  /// shifted sideways by [drift] at its foot.
  static void shaft(Canvas canvas, Offset from, double length, double breadth, Color color, {double drift = 0}) {
    final Offset to = from.translate(drift, length);
    final span = Offset(breadth, 0);
    canvas.drawPath(
      Path()..addPolygon([from - span * .18, from + span * .18, to + span, to - span], true),
      Paint()..shader = Gradient.linear(from, to, [color, color.withValues(alpha: 0)]),
    );
  }

  /// A row of fixtures every [spacing] pixels along [from] → [to], such as
  /// the lamps of a corridor or a hall.
  int row(Offset from, Offset to, double spacing, double radius, double power, Color color, {bool flame = false}) {
    final double length = (to - from).distance;
    final int count = spacing <= 0 ? 1 : (length / spacing).floor() + 1;
    var added = 0;
    for (var i = 0; i < count; i++) {
      final double t = count == 1 ? .5 : i / (count - 1);
      if (fixture(Offset.lerp(from, to, t)!, radius, power, color, flame: flame)) {
        added++;
      }
    }
    return added;
  }
}
