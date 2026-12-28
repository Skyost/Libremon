import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/effects/effect_shaders.dart';
import 'package:libremon/src/time/ambience.dart';

/// A breeze that varies smoothly across the world, from about -1.5 to 1.5.
/// Use it to sway grass, trees and smoke consistently.
double breeze(double time, double x, double y) => sin(time * 1.7 + x * .019 + y * .012) + .5 * sin(time * 3 + x * .01);

/// Weather drawn over the field: rain and snow through the precipitation
/// shader, otherwise falling leaves in autumn, fireflies at night and
/// floating dust by day. Each feature follows the [Ambience] settings.
class WeatherLayer {
  /// Weather drawn with [effects], scattered by [seed].
  WeatherLayer(this.effects, {this.seed = 793});

  /// The shaders for rain and snow.
  final EffectShaders effects;

  /// Fixes the position of the ambient particles.
  final int seed;

  final _paint = Paint();
  final _glow = Paint()..shader = Gradient.radial(Offset.zero, 10, const [Color(0xffffdc44), Color(0x00ffea6e)]);
  late final List<(double, double, double)> _particles = _seedParticles();

  List<(double, double, double)> _seedParticles() {
    final random = Random(seed);
    return List.generate(68, (_) => (.55 + random.nextDouble(), random.nextDouble(), random.nextDouble()), growable: false);
  }

  /// Draws over [size]. [worldOrigin] is the screen position of the world
  /// origin, so splashes stay on the ground while the camera moves.
  /// [blizzard] forces dense, wind-driven snow.
  void paint(
    Canvas canvas,
    Size size,
    Ambience ambience, {
    required double time,
    Offset worldOrigin = Offset.zero,
    bool blizzard = false,
  }) {
    if (!ambience.has(VisualEffect.particles)) {
      return;
    }
    final Weather weather = ambience.weather;
    if (blizzard || weather == Weather.snow || weather == Weather.rain) {
      final bool gust = blizzard && ambience.has(VisualEffect.wind);
      effects.precipitation(
        canvas,
        Offset.zero & size,
        time: time,
        snow: blizzard || weather == Weather.snow,
        wind: gust ? -1.35 : .18,
        gust: gust ? sin(time * 1.6) * 26 : 0,
        anchor: -worldOrigin,
      );
      return;
    }
    final double night = 1 - ambience.day;
    final leaves = weather == Weather.autumn;
    final double w = size.width;
    final double h = size.height;
    final Paint paint = _paint;
    for (var i = 0; i < (leaves ? 68 : 46); i++) {
      final (double speed, double y0, double x0) = _particles[i];
      final double y = (y0 * h + time * (leaves ? 59 : -10) * speed) % (h + 20) - 10;
      final double x = (x0 * w + time * (leaves ? 47 : 14) * speed + sin(time * speed + i) * 10) % (w + 10) - 5;
      final q = Offset(x, y);
      if (leaves || i % 8 == 0 && night < .4) {
        if (!ambience.has(VisualEffect.leaves)) {
          continue;
        }
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(time * speed + i);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: 8 * speed, height: 3 * speed),
          paint..color = leaves ? const Color(0xeed77532) : const Color(0xaae7dd67),
        );
        canvas.restore();
      } else {
        if (!ambience.has(night > .5 ? VisualEffect.fireflies : VisualEffect.dust)) {
          continue;
        }
        final double k = (sin(time * 2.7 + i) + 1) / 2;
        paint.color = Color.fromRGBO(255, 244, 154, k * (.42 + .54 * night));
        canvas.drawCircle(q, (1.3 + night) * speed, paint);
        if (night > .1 && ambience.has(VisualEffect.bloom)) {
          canvas
            ..save()
            ..translate(x, y)
            ..drawCircle(Offset.zero, 10, _glow..color = Color.fromRGBO(255, 255, 255, .4 * night * k))
            ..restore();
        }
      }
    }
  }
}
