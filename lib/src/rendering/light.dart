import 'dart:math';
import 'dart:ui';

/// How a light changes over time.
enum Pulse {
  /// A constant light, such as a lamp.
  steady,

  /// A flickering flame.
  candle,

  /// Brief flashes.
  flash,
}

/// A point light in screen coordinates.
class Light {
  /// A light at [at] reaching [radius] pixels with [power].
  const Light(
    this.at,
    this.radius,
    this.power, {
    this.color = const Color(0xffffad47),
    this.pulse = Pulse.candle,
    this.emission = 1,
  });

  /// Its position, in screen pixels.
  final Offset at;

  /// How far it reaches, in screen pixels.
  final double radius;

  /// Its strength, usually from 0 to 1.
  final double power;

  /// How much of it feeds the bloom.
  final double emission;

  /// Its colour.
  final Color color;

  /// How it flickers.
  final Pulse pulse;

  /// Rendered power at [t] seconds, including flicker.
  double intensity(double t) =>
      power *
      switch (pulse) {
        Pulse.steady => 1.0,
        Pulse.candle => .94 + .045 * sin(t * 5 + at.dx) + .015 * sin(t * 13),
        Pulse.flash => .8 + .2 * sin(t * 36),
      };
}

/// Keeps the [slots] lights that matter most near [focus], usually the
/// player. Flicker changes the rendered intensity, never the order of the
/// sources occupying the shader slots.
List<Light> visibleLights(List<Light> sources, Size size, Offset focus, {int slots = 10}) {
  final Rect view = Offset.zero & size;
  if (sources.length <= slots) {
    return [
      for (final l in sources)
        if (l.radius > 0 && l.power > 0 && view.inflate(l.radius).contains(l.at)) l,
    ];
  }
  final ranked = <({Light light, double score, int order})>[];
  for (final source in sources) {
    final double r = source.radius;
    if (r <= 0 || source.power <= 0 || !view.inflate(r).contains(source.at)) {
      continue;
    }
    final Offset delta = source.at - focus;
    final double proximity = 1 / (1 + delta.distanceSquared / (r * r + size.shortestSide * size.shortestSide * .12));
    ranked.add((light: source, score: source.power * proximity, order: ranked.length));
  }
  if (ranked.length > slots) {
    ranked.sort((a, b) {
      final int score = b.score.compareTo(a.score);
      return score != 0 ? score : a.order.compareTo(b.order);
    });
  }
  return [for (final e in ranked.take(slots)) e.light];
}
