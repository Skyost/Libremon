import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/rendering/rect_batch.dart';
import 'package:libremon/src/rendering/surface_maps.dart';

/// A path drawn along a centreline given in cells. Points may be half
/// cells, to centre a path between two rows. Segments must be horizontal
/// or vertical.
typedef Lane = List<(num, num)>;

/// The look of a painted path.
class LaneStyle {
  /// From the outermost course to the innermost: each course is a width
  /// added to the path width and a colour.
  const LaneStyle(this.courses, {this.surface = SurfaceKind.earth, this.speckles = const [], this.joints, this.cap = StrokeCap.butt, this.join = StrokeJoin.round});

  /// A trodden dirt track with grass verges.
  static const dirt = LaneStyle(
    [(6, Color(0x73799541)), (2, Color(0xffdcb16b)), (0, Color(0xffe8b776))],
    speckles: [Color(0x72bc874e), Color(0x9bffe4ae)],
  );

  /// Paving stones with a lit edge and joints.
  static const paved = LaneStyle(
    [(10, Color(0xff92795f)), (5, Color(0xffffe2a2)), (0, Color(0xffc19b77))],
    surface: SurfaceKind.stone,
    joints: Color(0x48805840),
    join: StrokeJoin.miter,
  );

  /// Each course, from outside in: extra width and colour.
  final List<(double, Color)> courses;

  /// The material recorded for the lighting.
  final SurfaceKind surface;

  /// Small marks scattered along the path, alternating colours.
  final List<Color> speckles;

  /// Lines across the path every 16 pixels, for paving.
  final Color? joints;

  /// How the ends of a lane look.
  final StrokeCap cap;

  /// How the turns of a lane look.
  final StrokeJoin join;
}

/// Paints paths, roads and streets along centrelines, so a level designer
/// gives a few points instead of placing every tile.
///
/// Paint them into the cached ground texture, under grass and actors. The
/// material texture given as `materials`, in the same coordinates, records
/// the [SurfaceKind], so the lighting treats a paved road as stone (feed it
/// to [SurfaceMaps.terrain] each frame). Paths are decoration: they never change collision.
class LanePainter {
  /// Paths for cells of [tileSize] map pixels.
  const LanePainter({this.tileSize = const Size.square(32)});

  /// The size of a cell, in map pixels.
  final Size tileSize;

  /// Centre of a logical cell, including fractional coordinates.
  Offset centre((num, num) p) => Offset((p.$1 + .5) * tileSize.width, (p.$2 + .5) * tileSize.height);

  /// The path through the centres of the cells of [lanes].
  Path path(Iterable<Lane> lanes) {
    final path = Path();
    for (final lane in lanes) {
      if (lane.isEmpty) {
        continue;
      }
      Offset p = centre(lane.first);
      path.moveTo(p.dx, p.dy);
      for (final (num, num) point in lane.skip(1)) {
        final Offset q = centre(point);
        if ((p.dx == q.dx) == (p.dy == q.dy)) {
          throw ArgumentError('Lane segments must be horizontal or vertical: $point');
        }
        path.lineTo(q.dx, q.dy);
        p = q;
      }
    }
    return path;
  }

  /// Paints [lanes] [width] pixels wide in [style]. [clip], such as the
  /// walkable land, keeps paths from crossing water or buildings.
  void paint(Canvas canvas, Iterable<Lane> lanes, LaneStyle style, {double? width, Path? clip, Canvas? materials, int seed = 0}) {
    paintPath(canvas, path(lanes), style, width: width, clip: clip, materials: materials, seed: seed);
  }

  /// Paint a precomputed route, including curves and paths with decorations.
  /// [materialExtra] is the total width added to the surface mask. By
  /// default it includes the outer course. Use zero for soft grass verges.
  void paintPath(Canvas canvas, Path route, LaneStyle style, {double? width, Path? clip, Canvas? materials, int seed = 0, double? materialExtra}) {
    if (style.courses.isEmpty) {
      return;
    }
    final double w = width ?? tileSize.width;
    canvas.save();
    if (clip != null) {
      canvas.clipPath(clip, doAntiAlias: false);
    }
    final pen = Paint()
      ..isAntiAlias = false
      ..style = PaintingStyle.stroke
      ..strokeCap = style.cap
      ..strokeJoin = style.join;
    for (final (extra, color) in style.courses) {
      canvas.drawPath(
        route,
        pen
          ..strokeWidth = w + extra
          ..color = color,
      );
    }
    final _Detail detail = _detail(route, style, w, seed);
    if (detail.speckles case final mesh?) {
      RectBatch.drawMesh(canvas, mesh);
    }
    if ((detail.joints, style.joints) case (final path?, final joint?)) {
      canvas.drawPath(
        path,
        pen
          ..strokeWidth = 2
          ..color = joint,
      );
    }
    canvas.restore();
    if (materials != null) {
      materials.save();
      if (clip != null) {
        materials.clipPath(clip, doAntiAlias: false);
      }
      materials
        ..drawPath(
          route,
          Paint()
            ..isAntiAlias = false
            ..style = PaintingStyle.stroke
            ..strokeWidth = w + (materialExtra ?? style.courses.first.$1)
            ..strokeJoin = style.join
            ..color = style.surface.ink,
        )
        ..restore();
    }
  }

  // The speckles and joints of a route are sampled once and kept with the
  // path while the style, width and seed stay the same.
  static final _sampled = Expando<_Detail>();

  _Detail _detail(Path route, LaneStyle style, double width, int seed) {
    final _Detail? cached = _sampled[route];
    if (cached != null && identical(cached.style, style) && cached.width == width && cached.seed == seed) {
      return cached;
    }
    final batch = RectBatch(1024);
    final List<int> colours = [for (final Color c in style.speckles) c.toARGB32()];
    final Path? joints = style.joints == null ? null : Path();
    for (final PathMetric metric in route.computeMetrics()) {
      if (colours.isNotEmpty) {
        for (double d = 2; d < metric.length; d += 3) {
          final Tangent t = metric.getTangentForOffset(d)!;
          final across = Offset(-t.vector.dy, t.vector.dx);
          final Offset s = t.position + across * (sin(17 * d + seed) * width * .46);
          batch.add(s.dx.roundToDouble(), s.dy.roundToDouble(), 2 + d.round() % 5.0, 2, colours[(d ~/ 11) % colours.length]);
        }
      }
      if (joints != null) {
        for (double d = 8; d < metric.length; d += 24) {
          final Tangent t = metric.getTangentForOffset(d)!;
          final Offset v = Offset(t.vector.dy, -t.vector.dx) * (width / 2);
          joints
            ..moveTo(t.position.dx - v.dx, t.position.dy - v.dy)
            ..lineTo(t.position.dx + v.dx, t.position.dy + v.dy);
        }
      }
    }
    return _sampled[route] = _Detail(style, width, seed, batch.build(), joints);
  }

  /// The cells where [walkable] is true, merged by rows, as a clip for
  /// [paint].
  Path land(int width, int height, bool Function(int x, int y) walkable) {
    final path = Path();
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        if (!walkable(x, y)) {
          continue;
        }
        final start = x;
        while (x + 1 < width && walkable(x + 1, y)) {
          x++;
        }
        path.addRect(Rect.fromLTWH(start * tileSize.width, y * tileSize.height, (x - start + 1) * tileSize.width, tileSize.height));
      }
    }
    return path;
  }
}

class _Detail {
  _Detail(this.style, this.width, this.seed, this.speckles, this.joints);

  final LaneStyle style;
  final double width;
  final int seed;
  final Vertices? speckles;
  final Path? joints;
}
