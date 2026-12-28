import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/effects/effect_shaders.dart';
import 'package:libremon/src/field/cells.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/field_map.dart';
import 'package:libremon/src/rendering/lighting.dart';
import 'package:libremon/src/rendering/rect_batch.dart';
import 'package:libremon/src/rendering/windows.dart';
import 'package:libremon/src/time/ambience.dart';

/// Particles floating in a cave.
enum CaveParticles {
  /// None.
  none,

  /// Water dripping from the ceiling and rippling on the floor.
  drips,

  /// Embers rising quickly, for volcanic caves.
  embers,

  /// Slow glowing motes, for crystal or moonlit caves.
  motes,
}

/// The look of a cave.
class CaveStyle {
  /// Describes a cave. [accent] tints the light shafts, ripples and motes.
  const CaveStyle({
    this.accent = const Color(0xffa9d8ff),
    this.exposure = .6,
    this.particles = CaveParticles.drips,
    this.shafts = true,
    this.cold = false,
    this.sea = false,
    this.mist = 0,
    this.water = const Color(0x55203550),
    this.daylight = false,
  });

  /// The colour of the minerals: light shafts, glints and motes.
  final Color accent;

  /// The light level of the cave, from 0 (black) to 1.
  final double exposure;

  /// What floats in the air.
  final CaveParticles particles;

  /// Whether thin shafts of light fall from cracks in the ceiling.
  final bool shafts;

  /// A frozen cave: brighter shafts and cold smoke.
  final bool cold;

  /// Sea water: stronger waves and brighter foam on the banks.
  final bool sea;

  /// Haze over the cave, from 0 to 1. It requires the fog effect.
  final double mist;

  /// Tint of underground water, over the water shader or the tiles.
  final Color water;

  /// Whether daylight reaches the cave, so it follows the time of day.
  final bool daylight;
}

/// Atmosphere for caves: dark water lapping at its banks, mist at the foot
/// of waterfalls, shafts of light from the ceiling and floating particles.
///
/// Paint it in map pixels, after the ground and before the characters.
/// Work is limited to the [visible] cells, with a margin for shafts and
/// mist whose source lies just off screen.
class CaveAtmosphere {
  /// Uses [effects] for the waterfall mist, when given.
  CaveAtmosphere({this.effects, this.tileSize = const Size.square(32)});

  /// The bundled shaders, for the mist at the foot of waterfalls.
  final EffectShaders? effects;

  /// Size of a cell, in map pixels.
  final Size tileSize;

  /// Paints the atmosphere of [map].
  ///
  /// [waterfall] marks cells of falling water. [visible] is the part of
  /// the map on screen, in map pixels. When [lighting] is given, its
  /// indoor light level and mist follow the [style].
  void paint(
    Canvas canvas,
    FieldMap map,
    CaveStyle style,
    Ambience ambience, {
    required double time,
    required Rect visible,
    bool Function(Cell cell)? waterfall,
    LightingPass? lighting,
    int seed = 0,
  }) {
    final double t = tileSize.width;
    // Detail is laid out on square cells; a taller cell stretches it.
    final double stretch = tileSize.height / t;
    final view = Rect.fromLTRB(visible.left, visible.top / stretch, visible.right, visible.bottom / stretch);
    if (lighting != null) {
      lighting
        ..outside = false
        ..roomDay = style.daylight ? style.exposure * .6 + style.exposure * .75 * ambience.day : style.exposure;
      if (style.mist > 0 && ambience.has(VisualEffect.fog)) {
        lighting.mist = style.mist;
      }
    }
    final int left = max(0, (view.left / t).floor() - 4);
    final int right = min(map.width, (view.right / t).ceil() + 4);
    final int top = max(0, (view.top / t).floor() - 6);
    final int bottom = min(map.height, (view.bottom / t).ceil() + 2);
    final bool particles = ambience.has(VisualEffect.particles);
    final bool haze = ambience.has(VisualEffect.fog);
    final bool glints = ambience.has(VisualEffect.reflection);
    final bool rays = ambience.has(VisualEffect.rays);
    final brush = Paint()..isAntiAlias = false;
    final double unit = t / 32;
    canvas
      ..save()
      ..scale(1, stretch)
      ..clipRect(Rect.fromLTWH(0, 0, map.width * t, map.height * t), doAntiAlias: false);
    // Water first, in one batch: the dark surface, lapping and glints.
    final RectBatch batch = _batch;
    final int accent = fadeArgb(style.accent.toARGB32(), .55);
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final Point<int> p = Cell(x, y);
        if (map.at(p) != Surface.water || (waterfall?.call(p) ?? false)) {
          continue;
        }
        _bank(batch, map, p, style, glints, time);
        final int hash = cellHash(x, y, seed) % 109;
        if (glints && hash % 7 == 1) {
          final double a = x * t;
          final double b = y * t;
          final double dx = (13 + 6 * sin(2 * time + hash)) * unit;
          batch
            ..add(a + dx, b + 18 * unit, 7 * unit, unit, accent)
            ..add(a + dx + 8 * unit, b + 15 * unit, 3 * unit, unit, 0x9fe5ffff);
        }
      }
    }
    batch.draw(canvas);
    // Then light, spray and particles over it.
    for (var y = top; y < bottom; y++) {
      for (var x = left; x < right; x++) {
        final Point<int> p = Cell(x, y);
        final double a = x * t;
        final double b = y * t;
        final int hash = cellHash(x, y, seed) % 109;
        final Surface surface = map.at(p);
        if (waterfall?.call(p) ?? false) {
          final bool foot = !(waterfall?.call(p + Facing.down.delta) ?? false);
          if (foot && haze) {
            effects?.smoke(canvas, Rect.fromLTWH(a - 8 * unit, b - 2 * unit, t + 16 * unit, 36 * unit), time: time, cold: true, drift: .05);
          }
        } else if (surface == Surface.wall && map.at(p + Facing.down.delta) == Surface.floor) {
          // A crack in the ceiling, where light and water come through.
          if (style.shafts && rays && hash % 13 == 2) {
            paintSunShaft(
              canvas,
              Offset(a + 14 * unit, b - 24 * unit),
              189 * unit,
              49 * unit,
              style.accent.withValues(alpha: style.cold ? .18 : .13),
              drift: -36 * unit,
            );
          }
          if (particles && style.particles == CaveParticles.drips && hash % 4 == 0) {
            drip(canvas, a + (10 + hash % 14) * unit, b, (time * .36 + hash * .37) % 1, unit, brush);
          }
        }
        if (particles && hash % 8 == 2 && (style.particles == CaveParticles.embers || style.particles == CaveParticles.motes)) {
          final fire = style.particles == CaveParticles.embers;
          mote(canvas, Offset(a, b), hash, time, unit, brush, style.accent, ember: fire);
        }
      }
    }
    canvas.restore();
  }

  final _batch = RectBatch(512);

  /// Draws one floating mote or ember with the speed and phase of its cell.
  static void mote(Canvas canvas, Offset origin, int seed, double time, double unit, Paint brush, Color color, {bool ember = false, double? verticalUnit, double opacity = .65}) {
    final double q = (time * (ember ? .47 : .21) + seed * .27) % 1;
    final Offset at = origin.translate((13 + sin(q * 6 + seed) * 9) * unit, (27 - q * (ember ? 55 : 29)) * (verticalUnit ?? unit));
    canvas.drawCircle(at, unit * (.52 + q), brush..color = color.withValues(alpha: sin(q * pi) * opacity));
  }

  /// A drop falls from the ceiling, then spreads a ripple on the floor.
  static void drip(Canvas canvas, double x, double b, double phase, double unit, Paint brush, {double? verticalUnit}) {
    final double sy = verticalUnit ?? unit;
    if (phase < .26) {
      final double v = b + (7 + 39 * pow(phase / .26, 2)) * sy;
      canvas.drawRect(Rect.fromLTWH(x, v, 1.5 * unit, 4 * sy), brush..color = const Color(0xbdbeecfb));
    } else if (phase < .63) {
      final double m = (phase - .26) / .37;
      canvas.drawOval(
        Rect.fromLTWH(x - 10 * m * unit, b + (46 - 4 * m) * sy, 20 * m * unit, 8 * m * sy),
        Paint()
          ..color = Color.fromRGBO(161, 226, 250, .53 * (1 - m))
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * .9,
      );
    }
  }

  /// Darkens the water and laps against the banks around [p].
  void _bank(RectBatch batch, FieldMap map, Cell p, CaveStyle style, bool glints, double time) {
    final double t = tileSize.width;
    final double unit = t / 32;
    final double x = p.x * t;
    final double y = p.y * t;
    batch.add(x, y, t, t, style.water.toARGB32());
    for (final Facing dir in Facing.values) {
      final Surface next = map.at(p + dir.delta);
      if (next == Surface.water || next == Surface.pit) {
        continue;
      }
      final horizontal = dir.y != 0;
      final double u = x + (dir.x > 0 ? t : 0);
      final double v = y + (dir.y > 0 ? t : 0);
      for (var j = 0; j < 4; j++) {
        final double k = j * 8.0 * unit;
        final double wave = sin(time * 1.72 + ((horizontal ? u : v) + k) * .078 / unit);
        final double depth = ((next == Surface.wall ? 8 : 4) + (style.sea ? 3 : 1.6) * wave) * unit;
        final double a = u + (horizontal ? k : -depth * max(0, dir.x));
        final double b = v + (horizontal ? -depth * max(0, dir.y) : k);
        batch.add(a, b, horizontal ? 8 * unit : depth, horizontal ? depth : 8 * unit, 0x87132743);
        if (!glints) {
          continue;
        }
        final double dx = horizontal ? u + k : u - dir.x * depth;
        final double dy = horizontal ? v - dir.y * depth : v + k;
        final int alpha = ((((style.sea ? .48 : .23) + wave * .16).clamp(0, 1)) * 255).round();
        batch.add(dx, dy, horizontal ? 8 * unit : 1.5 * unit, horizontal ? 1.5 * unit : 8 * unit, (alpha << 24) | 0xb0f3eb);
      }
    }
  }
}
