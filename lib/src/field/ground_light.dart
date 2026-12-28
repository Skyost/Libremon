import 'dart:math';
import 'dart:ui';

/// Horizontal and vertical travel of a ground shadow per pixel of height.
/// Keep the solar direction shared across all field objects.
class GroundLight {
  /// The sun at [hour].
  GroundLight(double hour) : east = cos((hour - 6) * pi / 12), low = 1 - max(0.0, sin((hour - 6) * pi / 12));

  /// How far east the sun is, from -1 to 1.
  final double east;

  /// How low the sun is, from 0 at noon to 1 at the horizon.
  final double low;

  /// The direction and length of a shadow of unit height.
  Offset get direction => Offset(-east * (.23 + .20 * low), .13 + .15 * low);

  // The visible rise includes the foreshortened roof. Only the vertical
  // component projects past the base, even at a very low sun angle.
  /// The offset of the shadow of a building [rise] pixels high.
  Offset buildingShadow(double rise) => direction * (rise * .48).clamp(28.0, 170.0);

  /// Map an upright sprite with its soles at (0,0) onto the ground.
  void project(Canvas canvas, Offset foot) {
    final Offset d = direction;
    canvas.translate(foot.dx, foot.dy);
    canvas.skew(d.dx / d.dy, 0);
    canvas.scale(1, -d.dy);
  }

  /// Displace the crown in screen space without translating the root.
  static void bend(Canvas canvas, double root, double height, double offset) {
    canvas.translate(0, root);
    canvas.skew(-offset / height, 0);
    canvas.translate(0, -root);
  }
}
