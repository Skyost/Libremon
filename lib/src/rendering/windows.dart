import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/effects/effect_shaders.dart';
import 'package:libremon/src/rendering/interior_light.dart';
import 'package:libremon/src/rendering/light.dart';
import 'package:libremon/src/rendering/surface_maps.dart';
import 'package:libremon/src/time/ambience.dart';

/// A window seen from inside a room: [panes] panes of [paneWidth] pixels
/// separated by [mullion] pixels, starting at [rect]'s top left.
typedef WindowPanes = ({Rect rect, int panes, double paneWidth, double mullion});

/// Paints the sky through a window: dark blue at night, orange at dusk,
/// grey in the rain, white in the mist, falling snow or leaves, then the
/// glass shader when [effects] is given. Adds a bloom source to [maps].
/// [project] maps pane coordinates to the screen, keeping shader inputs
/// and particle motion in local pixels. [nightGlints] adds lamp reflections.
void paintWindowFromInside(
  Canvas canvas,
  WindowPanes window,
  Ambience ambience, {
  required double time,
  EffectShaders? effects,
  SurfaceMaps? maps,
  Rect Function(double, double, double, double)? project,
  bool nightGlints = false,
  double? particleSize,
}) {
  final (:rect, :panes, :paneWidth, :mullion) = window;
  final Rect Function(double, double, double, double) place = project ?? Rect.fromLTWH;
  final Rect bounds = place(rect.left, rect.top, rect.width, rect.height);
  final mask = Path();
  for (var i = 0; i < panes; i++) {
    mask.addRect(
      place(rect.left + i * (paneWidth + mullion), rect.top, paneWidth, rect.height),
    );
  }
  canvas.save();
  canvas.clipPath(mask, doAntiAlias: false);
  final double night = 1 - ambience.day;
  final brush = Paint()..isAntiAlias = false;
  void tint(Color color, double amount) {
    if (amount <= 0) {
      return;
    }
    canvas.drawRect(bounds, brush..color = color.withValues(alpha: amount.clamp(0, 1)));
  }

  tint(const Color(0xff171c4f), .77 * night);
  tint(const Color(0xfff87639), .5 * ambience.twilight);
  if (nightGlints && night > 0) {
    brush.color = Color.fromRGBO(255, 218, 122, .89 * night);
    for (var i = 0; i < panes; i++) {
      final double x = rect.left + i * (paneWidth + mullion) + paneWidth * 5 / 12;
      canvas.drawRect(place(x, rect.top + rect.height * .7, paneWidth / 8, paneWidth / 12), brush);
    }
  }
  final Weather weather = ambience.weather;
  if (weather == Weather.mist && ambience.has(VisualEffect.fog)) {
    tint(const Color(0xffe9eef8), .52);
  } else if (weather case Weather.rain || Weather.snow || Weather.autumn) {
    final rain = weather == Weather.rain;
    final leaf = weather == Weather.autumn;
    tint(
      rain
          ? const Color(0xff344575)
          : leaf
          ? const Color(0xffffa850)
          : const Color(0xffe1f4ff),
      rain ? .41 : .28,
    );
    if (!rain && ambience.has(leaf ? VisualEffect.leaves : VisualEffect.particles)) {
      brush.color = leaf ? const Color(0xffc25228) : const Color(0xeeffffff);
      final double unit = particleSize ?? rect.height / 40;
      for (var i = 0; i < panes * 3; i++) {
        final double phase = (i * .618 + time * (leaf ? .32 : .54)) % 1;
        final double u = rect.left + (i * 19 * unit + 5 * unit * sin(time * 1.4 + i)) % rect.width;
        canvas.drawRect(
          place(u, rect.top + phase * rect.height, (leaf ? 4 : 2) * unit, 2 * unit),
          brush,
        );
      }
    }
  }
  effects?.glass(
    canvas,
    bounds,
    time: time,
    pane: rect.size,
    daylight: ambience.day,
    rain: weather == Weather.rain && ambience.has(VisualEffect.particles) ? 1 : 0,
    reflections: ambience.has(VisualEffect.reflection) ? 1 : 0,
  );
  maps?.emit(bounds, const Color(0xffffda8b), .24 * ambience.day);
  canvas.restore();
}

/// A shaft of sunlight falling from a window onto the floor. [drift] skews
/// it with the hour; [sunDrift] gives a sensible value.
void paintSunShaft(
  Canvas canvas,
  Offset from,
  double length,
  double breadth,
  Color color, {
  double drift = 0,
}) => InteriorLight.shaft(canvas, from, length, breadth, color, drift: drift);

/// Horizontal skew of sun shafts for the hour: the sun moves across the
/// sky, so the shafts swing from one side to the other.
double sunDrift(Ambience ambience, double length) => cos((ambience.hour - 6) * pi / 12) * length * .5;

/// The colour of daylight entering a room.
Color daylightColor(Ambience ambience, {bool coast = false, double? daylight}) {
  final Color sky = Color.lerp(
    const Color(0xff93adff),
    coast ? const Color(0xffd7fff7) : const Color(0xffffefb8),
    daylight ?? ambience.day,
  )!;
  return Color.lerp(sky, const Color(0xffff9863), ambience.twilight)!;
}

/// A window seen from outside. At night the glass glows warm, flickers a
/// little and spills a soft light onto the ground below. Returns the light
/// to add to the lighting pass, or null by day.
Light? paintLitWindow(
  Canvas canvas,
  Rect glass,
  Ambience ambience, {
  required double time,
  double seed = 0,
  Color warm = const Color(0xffffc76b),
  SurfaceMaps? maps,
  bool occupied = true,
}) {
  final double night = (1 - ambience.day) * (occupied ? 1 : .25);
  if (night <= .02) {
    return null;
  }
  final double flicker = .92 + .08 * sin(time * 2.3 + seed * 7.1) * sin(time * 5.9 + seed * 3.3);
  final double strength = night * flicker;
  canvas.drawRect(
    glass,
    Paint()
      ..shader = Gradient.linear(glass.topCenter, glass.bottomCenter, [
        warm.withValues(alpha: .95 * strength),
        Color.lerp(warm, const Color(0xffff8a3c), .45)!.withValues(alpha: .85 * strength),
      ]),
  );
  maps?.emit(glass, warm, .8 * strength);
  final Offset sill = glass.bottomCenter;
  return Light(
    sill.translate(0, glass.height * .6),
    glass.width * 2.4,
    .5 * strength,
    color: warm,
    pulse: Pulse.steady,
    emission: .2,
  );
}
