import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/rendering/light.dart';

/// Paints a door opening, from 0 (closed) to 1 (open).
///
/// [src] is the closed door in [sheet], drawn at [dst]. A sliding door
/// splits in the middle. A hinged door swings inwards and darkens.
/// Returns a warm light spilling from the doorway at night, to add to
/// the lighting, or null.
Light? paintDoor(
  Canvas canvas,
  Image sheet,
  Rect src,
  Rect dst, {
  required double progress,
  bool sliding = false,
  double night = 0,
  Color interior = const Color(0xff171831),
}) {
  if (progress <= 0) {
    return null;
  }
  final ink = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;
  canvas.save();
  canvas.clipRect(dst, doAntiAlias: false);
  canvas.drawRect(
    dst,
    Paint()
      ..shader = Gradient.linear(
        dst.topCenter,
        dst.bottomCenter,
        [interior, Color.lerp(interior, const Color(0xff7a5a50), .35)!, const Color(0xffa86c49)],
        const [0, .79, 1],
      ),
  );
  final double u = progress * progress * (3 - 2 * progress);
  final double sx = dst.width / src.width;
  if (sliding) {
    final double half = src.width / 2;
    final double shift = (half * u).roundToDouble() * sx;
    final leftSrc = Rect.fromLTWH(src.left, src.top, half, src.height);
    final rightSrc = Rect.fromLTWH(src.left + half, src.top, half, src.height);
    final leftDst = Rect.fromLTWH(dst.left - shift, dst.top, dst.width / 2, dst.height);
    final rightDst = Rect.fromLTWH(dst.center.dx + shift, dst.top, dst.width / 2, dst.height);
    canvas.drawImageRect(sheet, leftSrc, leftDst, ink);
    canvas.drawImageRect(sheet, rightSrc, rightDst, ink);
  } else {
    final double width = (dst.width * cos(u * pi * .46)).roundToDouble();
    final panel = Rect.fromLTWH(dst.left, dst.top, width, dst.height);
    canvas.drawImageRect(sheet, src, panel, ink);
    canvas.drawRect(panel, Paint()..color = Color.fromRGBO(34, 20, 40, u * .43));
  }
  canvas.restore();
  final double spill = u * night;
  if (spill <= 0) {
    return null;
  }
  final Offset sill = dst.bottomCenter;
  final double gap = dst.width / 2 * u;
  final Offset end = sill.translate(0, dst.height * .5);
  canvas.drawPath(
    Path()..addPolygon([
      sill.translate(-gap, 0),
      sill.translate(gap, 0),
      end.translate(gap * 1.5, 0),
      end.translate(-gap * 1.5, 0),
    ], true),
    Paint()
      ..shader = Gradient.linear(sill, end, [
        Color.fromRGBO(255, 196, 88, .31 * spill),
        const Color(0x00ffbb66),
      ]),
  );
  return Light(
    sill,
    dst.width * 2.2,
    .74 * spill,
    pulse: Pulse.steady,
    color: const Color(0xffffcd79),
  );
}
