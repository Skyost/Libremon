import 'dart:typed_data';
import 'dart:ui';

import 'package:libremon/src/field/ground_light.dart';
import 'package:libremon/src/rendering/light.dart';
import 'package:libremon/src/rendering/surface_maps.dart';

/// Shadows of characters and props on the ground.
///
/// [castShadow] projects the silhouette of a sprite away from the sun with
/// [GroundLight], [shade] darkens a soft ellipse under feet and objects, and
/// [lampShadow] casts a silhouette away from a nearby point light, at
/// night. Each one also marks the contact for the lighting when given
/// [SurfaceMaps].
class SpriteShadows {
  /// Shadows for the sun at [hour]. [daylight] (0 to 1) scales the sun
  /// shadows: they vanish at night.
  SpriteShadows({required double hour, this.daylight = 1, this.color = const Color(0xff131f35), this.maps}) : sun = GroundLight(hour);

  /// Reuses the same projection as other scenery in the frame.
  SpriteShadows.fromSun(this.sun, {this.daylight = 1, this.color = const Color(0xff131f35), this.maps});

  /// The sun of the hour.
  final GroundLight sun;

  /// Daylight, from 0 to 1.
  final double daylight;

  /// The colour of the shadows.
  final Color color;

  /// Receives the contact shadows, for the lighting.
  final SurfaceMaps? maps;

  double? _strength;
  final _shadowInk = Paint()..filterQuality = FilterQuality.none;
  late final Paint _shade = _shadeInk(1);

  Paint _shadeInk(double opacity) => Paint()
    ..shader = Gradient.radial(Offset.zero, 1, [
      color.withValues(alpha: .60 * opacity),
      color.withValues(alpha: 0),
    ]);

  /// Contact mask shared by retained groups of props and individual shadows.
  static Rect contactBounds(Offset center, double rx, double ry) => Rect.fromCenter(center: center, width: rx * 1.54, height: ry * 1.12);

  /// A soft ellipse of radii [rx] and [ry] centred on [center].
  void shade(Canvas canvas, Offset center, double rx, double ry, {double opacity = 1}) {
    if (opacity <= 0) {
      return;
    }
    maps?.contact(contactBounds(center, rx, ry), opacity);
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(rx, ry)
      ..drawCircle(
        Offset.zero,
        1,
        opacity == 1 ? _shade : _shadeInk(opacity),
      )
      ..restore();
  }

  /// The [src] part of [sprite], drawn standing [box] large with its feet
  /// at [foot], projected away from the sun.
  void castShadow(Canvas canvas, Image sprite, Rect src, Offset foot, Size box, {double opacity = 1}) {
    final double strength = .24 * daylight * opacity;
    if (strength <= 0) {
      return;
    }
    canvas.save();
    sun.project(canvas, foot);
    _silhouette(canvas, sprite, src, box, strength);
    canvas.restore();
  }

  /// The same silhouette cast away from [light], fading with distance, for
  /// characters walking past a lamp at night. Up to [reach] times the
  /// light radius.
  void lampShadow(Canvas canvas, Image sprite, Rect src, Offset foot, Size box, Light light, {double opacity = 1, double reach = .8}) {
    final Offset away = foot - light.at;
    final double distance = away.distance;
    final double limit = light.radius * reach;
    if (distance < 1 || distance > limit) {
      return;
    }
    final double strength = .3 * (1 - distance / limit) * (1 - daylight) * opacity * light.power.clamp(0, 1);
    if (strength <= 0) {
      return;
    }
    final Offset d = away / distance;
    // Longer shadows further from the light, flattened on the ground.
    final double length = .35 + distance / limit * .5;
    canvas
      ..save()
      ..translate(foot.dx, foot.dy)
      ..transform(
        Float64List.fromList([
          // The sprite's up axis (0, -1) maps to the direction away from the light.
          // Keep the cross axis off the light ray, even when both feet
          // share a row. A horizontal projection must not collapse to a line.
          d.dy, -d.dx * .6, 0, 0,
          -d.dx * length, -d.dy * length, 0, 0,
          0, 0, 1, 0,
          0, 0, 0, 1,
        ]),
      );
    _silhouette(canvas, sprite, src, box, strength);
    canvas.restore();
  }

  void _silhouette(Canvas canvas, Image sprite, Rect src, Size box, double strength) {
    if (_strength != strength) {
      _strength = strength;
      _shadowInk.colorFilter = ColorFilter.mode(color.withValues(alpha: strength.clamp(0, 1)), BlendMode.srcIn);
    }
    canvas.drawImageRect(sprite, src, Rect.fromLTWH(-box.width / 2, -box.height, box.width, box.height), _shadowInk);
  }
}
