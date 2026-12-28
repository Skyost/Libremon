import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:libremon/src/field/boards.dart';
import 'package:libremon/src/field/cells.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/rendering/frame_slices.dart';
import 'package:libremon/src/rendering/rect_batch.dart';

/// The five tones of painted planks.
class TimberStyle {
  /// Planks with a [face], a [dark] alternate board, a lit [rim], [grain]
  /// lines and the [seam] between boards, which also colours beams.
  const TimberStyle({required this.face, required this.dark, required this.rim, required this.grain, required this.seam, this.light = const Color(0xffd5a779)});

  /// Warm brown boards.
  static const oak = TimberStyle(face: Color(0xffb77d52), dark: Color(0xffa76748), rim: Color(0xffe0b471), grain: Color(0xff995d39), seam: Color(0xff593f39));

  /// Reddish cedar.
  static const cedar = TimberStyle(face: Color(0xffc08b5f), dark: Color(0xffb58054), rim: Color(0xffe6b478), grain: Color(0xff9d694a), seam: Color(0xff784c3c));

  /// Weathered grey wood.
  static const driftwood = TimberStyle(face: Color(0xffc3b79d), dark: Color(0xffbcaa8d), rim: Color(0xffead8b2), grain: Color(0xffa2957e), seam: Color(0xff796c5d));

  /// Board face.
  final Color face;

  /// Every third board.
  final Color dark;

  /// The lit edge of a board.
  final Color rim;

  /// Grain and knots.
  final Color grain;

  /// Gaps, nails and beams.
  final Color seam;

  /// The highlight along beams and post caps.
  final Color light;
}

// Planks colours as packed integers for the batch.
class _Timber with BoardPattern {
  _Timber._(TimberStyle s) : face = s.face.toARGB32(), dark = s.dark.toARGB32(), rim = s.rim.toARGB32(), grain = s.grain.toARGB32(), seam = s.seam.toARGB32(), light = s.light.toARGB32();

  static final _cache = Expando<_Timber>();
  factory _Timber.of(TimberStyle style) => _cache[style] ??= _Timber._(style);

  @override
  final int face;
  @override
  final int dark;
  @override
  final int rim;
  @override
  final int grain;
  @override
  final int seam;
  final int light;
}

/// Procedural set pieces painted into the baked ground: decks, piers and
/// bridges, stepping stones, stairs, snow cover and small waterfalls.
///
/// Coordinates are in map pixels; details are drawn for cells of 32 pixels
/// and scaled to [tileSize].
class GroundDressing {
  /// Dressing for cells of [tileSize].
  GroundDressing({this.tileSize = const Size.square(32)});

  /// The size of a cell, in map pixels.
  final Size tileSize;

  /// Height of one board, in pixels of a 32 pixel cell.
  static const int pitch = BoardPattern.pitch;

  final _pen = Paint()..isAntiAlias = false;

  void _oval(Canvas canvas, double x, double y, double rx, double ry, Color color) => canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), _pen..color = color);

  /// One cell of boards at cell [p]. With [across], the boards run from top
  /// to bottom, as on a bridge spanning left to right. [seed] varies the
  /// grain.
  void boards(Canvas canvas, Cell p, TimberStyle style, {bool across = false, int seed = 0}) => tileSize.paintIn(canvas, () {
    _boards(p.x * 32.0, p.y * 32.0, _Timber.of(style), across, seed);
    _batch.draw(canvas);
  });

  final _batch = RectBatch(1024);

  void _boards(double x, double y, _Timber s, bool across, int seed) {
    s.draw(
      seed,
      (u, v, w, h, color) => _batch.add(x + u, y + v, w.toDouble(), h.toDouble(), color),
      vertical: across,
    );
  }

  /// Decks, piers and bridges over every cell where [deck] is true.
  ///
  /// Boards run across the longer span. Sides over [water] get a beam and,
  /// every other cell, a post; sides onto land stay open for the path.
  /// [bounds] limits the cells visited, in cells, so a large map can be
  /// painted over several frames with the same result.
  void decks(Canvas canvas, Rectangle<int> bounds, bool Function(Cell cell) deck, TimberStyle style, {required bool Function(Cell cell) water}) {
    final _Timber t = _Timber.of(style);
    final int right = bounds.left + bounds.width;
    final int bottom = bounds.top + bounds.height;
    // The length of the run through a cell, measured once per run.
    int span(Cell p, Facing a) {
      var n = 1;
      for (final Facing f in [a, a.opposite]) {
        for (Cell q = p + f.delta; deck(q); q += f.delta) {
          n++;
        }
      }
      return n;
    }

    final down = List<(int, int)?>.filled(bounds.width, null);
    final posts = <(double, double, double, double, Color)>[];
    tileSize.paintIn(canvas, () {
      for (int y = bounds.top; y < bottom; y++) {
        (int, int)? across;
        for (int x = bounds.left; x < right; x++) {
          final Cell p = Cell(x, y);
          if (!deck(p)) {
            across = null;
            continue;
          }
          across ??= (x, span(p, Facing.right));
          final int column = x - bounds.left;
          final (int, int)? cached = down[column];
          final int vertical;
          if (cached != null && cached.$1 >= y) {
            vertical = cached.$2;
          } else {
            vertical = span(p, Facing.down);
            var end = y;
            while (deck(Cell(x, end + 1))) {
              end++;
            }
            down[column] = (end, vertical);
          }
          final double u = x * 32.0;
          final double v = y * 32.0;
          _boards(u, v, t, across.$2 > vertical, x + 2 * y);
          for (final Facing f in Facing.values) {
            final Cell q = p + f.delta;
            if (deck(q) || !water(q)) {
              continue;
            }
            const beam = 5.0;
            if (f.x != 0) {
              final double edge = u + (f.x < 0 ? 0 : 32 - beam);
              _batch
                ..add(edge, v, beam, 32, t.seam)
                ..add(edge + 1, v, 3, 32, t.light);
              if (y.isEven) {
                final double c = edge + beam / 2;
                posts
                  ..add((c, v + 6, 4.5, 5, style.seam))
                  ..add((c, v + 4, 3.5, 4, style.rim));
              }
            } else {
              final double edge = v + (f.y < 0 ? 0 : 32 - beam);
              _batch
                ..add(u, edge, 32, beam, t.seam)
                ..add(u, edge + 1, 32, 2, t.light);
              if (x.isEven) {
                final double c = u + 16;
                posts
                  ..add((c, edge + beam / 2, 5, 4.5, style.seam))
                  ..add((c, edge + beam / 2 - 2, 4, 3.5, style.rim));
              }
            }
          }
        }
      }
      _batch.draw(canvas);
      // Posts only spill over water, so drawing them last keeps the order.
      for (final (double x, double y, double rx, double ry, Color color) in posts) {
        _oval(canvas, x, y, rx, ry, color);
      }
    });
  }

  /// Flat stones at each of [centres], in map pixels, with moss at their
  /// feet. [seed] varies their size and tilt.
  void steppingStones(
    Canvas canvas,
    List<Offset> centres, {
    Color stone = const Color(0xffbd825b),
    Color top = const Color(0xffe6bc8a),
    Color shade = const Color(0xff765949),
    Color moss = const Color(0x37a79d43),
    int seed = 0,
  }) {
    final double k = tileSize.unit;
    for (final (int i, Offset c) in centres.indexed) {
      final int h = cellHash(i, 0, seed);
      final double r = (12 + h % 5) * k;
      final double x = c.dx;
      final double y = c.dy;
      _oval(canvas, x + (h.isEven ? -1 : 1) * 8 * k, y + 4 * k, r * .7, r * .5, moss);
      _oval(canvas, x, y + 2 * k, r, r * .72, shade);
      _oval(canvas, x, y, r, r * .72, stone);
      _oval(canvas, x, y - k, r - k, r * .64, top);
      _oval(canvas, x - k, y - 3 * k, r * .78, r * .42, Color.lerp(top, const Color(0xffffffff), .3)!);
    }
  }

  /// A flight of [steps] stone steps, each one row lower and wider, from a
  /// top step at [left], [top] that is [width] pixels wide, in map pixels.
  /// Each step is [rise] pixels deep. Cheeks frame both ends.
  void stairs(
    Canvas canvas,
    double left,
    double top,
    double width,
    int steps, {
    double rise = 10,
    Color tread = const Color(0xffaeafb9),
    Color nosing = const Color(0xfff0eff4),
    Color riser = const Color(0xff545667),
    Color cheek = const Color(0xff593f39),
  }) {
    final double k = tileSize.unit;
    final int base = riser.toARGB32();
    final int step = tread.toARGB32();
    final int lip = nosing.toARGB32();
    final int joint = fadeArgb(base, .5);
    final int side = cheek.toARGB32();
    final int inner = Color.lerp(tread, cheek, .35)!.toARGB32();
    final RectBatch batch = _batch;
    for (var row = 0; row < steps; row++) {
      final double y = top + row * rise;
      final double w = width + row * 2 * k;
      final double x = left - row * k;
      batch
        ..add(x, y, w, rise, base)
        ..add(x, y, w, rise * .6, step)
        ..add(x, y, w, 2 * k, lip);
      for (double i = 16 * k * (row % 2); i < w - 2 * k; i += 32 * k) {
        batch.add(x + i, y, k, rise * .7, joint);
      }
      for (final double u in [x, x + w - 9 * k]) {
        batch
          ..add(u, y, 9 * k, rise, side)
          ..add(u + 2 * k, y, 5 * k, rise, inner);
      }
    }
    batch.draw(canvas);
  }
}

/// Snow over a whole map, thick where [depth] is near 1 and thin where it
/// is near 0, as a smooth field with no seams between tiles.
///
/// The field is sampled every half cell and blended across, so a ledge or a
/// path is covered continuously. Draw it into the baked ground, above the
/// tiles and below raised details.
class SnowCover {
  /// Snow on a [width] × [height] map, of thickness [depth] at each point,
  /// in cells.
  SnowCover(this.width, this.height, this.depth, {this.tileSize = const Size.square(32), this.color = const Color(0xffdeefff)});

  /// Snow that is thick along [side] of the map and thins out away from
  /// it, with an irregular edge: full up to [start] cells from that side,
  /// gone beyond [end].
  factory SnowCover.drift(
    int width,
    int height, {
    required Facing side,
    required double start,
    required double end,
    double roughness = .2,
    Size tileSize = const Size.square(32),
    Color color = const Color(0xffdeefff),
  }) {
    double depth(double x, double y) {
      final double from = switch (side) {
        Facing.up => y,
        Facing.down => height - y,
        Facing.left => x,
        Facing.right => width - x,
      };
      final double noise = (sin(x * .6 + y * .51) * .8 + cos(x * 1.8 - y * .8) * .25) * roughness;
      final double t = ((from - start) / max(1e-6, end - start)).clamp(0.0, 1.0) + noise;
      return (1 - t).clamp(0.0, 1.0);
    }

    return SnowCover(width, height, depth, tileSize: tileSize, color: color);
  }

  /// Width of the map, in cells.
  final int width;

  /// Height of the map, in cells.
  final int height;

  /// Thickness from 0 to 1 at a point, in cells.
  final double Function(double x, double y) depth;

  /// The size of a cell, in map pixels.
  final Size tileSize;

  /// The colour of thick snow.
  final Color color;

  Vertices? _mesh;
  double? _meshOpacity;
  final _paint = Paint();

  /// Paints the snow, at most [opacity] opaque. The mesh is built on the
  /// first call and kept while [opacity] stays the same.
  void paint(Canvas canvas, {double opacity = .8}) {
    if (_mesh == null || _meshOpacity != opacity) {
      _mesh?.dispose();
      _mesh = _build(opacity);
      _meshOpacity = opacity;
    }
    canvas.drawVertices(_mesh!, BlendMode.dst, _paint);
  }

  Vertices _build(double opacity) {
    final int stride = width * 2 + 1;
    final int rows = height * 2 + 1;
    final points = Float32List(stride * rows * 2);
    final colors = Int32List(stride * rows);
    final indices = Int32List(width * height * 4 * 6);
    final int rgb = color.toARGB32() & 0xffffff;
    var n = 0;
    var k = 0;
    for (var j = 0; j < rows; j++) {
      for (var i = 0; i < stride; i++) {
        points[n * 2] = i * tileSize.width / 2;
        points[n * 2 + 1] = j * tileSize.height / 2;
        final int alpha = (depth(i / 2, j / 2).clamp(0.0, 1.0) * opacity * 255).round();
        colors[n] = ((alpha << 24) | rgb).toSigned(32);
        if (i > 0 && j > 0) {
          indices
            ..[k++] = n - stride - 1
            ..[k++] = n - stride
            ..[k++] = n
            ..[k++] = n
            ..[k++] = n - 1
            ..[k++] = n - stride - 1;
        }
        n++;
      }
    }
    if (stride * rows <= 65536) {
      return Vertices.raw(VertexMode.triangles, points, colors: colors, indices: Uint16List.fromList(indices));
    }
    // Large maps exceed 16-bit indices: repeat the shared corners instead.
    final flat = Float32List(indices.length * 2);
    final flatColors = Int32List(indices.length);
    for (var i = 0; i < indices.length; i++) {
      flat[i * 2] = points[indices[i] * 2];
      flat[i * 2 + 1] = points[indices[i] * 2 + 1];
      flatColors[i] = colors[indices[i]];
    }
    return Vertices.raw(VertexMode.triangles, flat, colors: flatColors);
  }

  /// Releases the mesh.
  void dispose() {
    _mesh?.dispose();
    _mesh = null;
  }
}

/// A small waterfall pouring over a ledge, with rocks on either side and
/// foam where it lands. Paint it every frame.
class Cascade {
  /// A waterfall whose foot is at [foot], in map pixels, dropping [drop]
  /// pixels. A [narrow] one is a seep of a few streams.
  const Cascade(
    this.foot, {
    this.drop = 72,
    this.pool,
    this.lip,
    this.fleck,
    this.narrow = false,
    this.tileSize = const Size.square(32),
    this.water = const Color(0xff67c6d6),
    this.deep = const Color(0xff2788a0),
    this.foam = const Color(0xfff0ffff),
    this.rock = const Color(0xff484654),
    this.rockFace = const Color(0xff756977),
    this.rockTop = const Color(0xffa48b76),
    this.moss = const Color(0xff789a50),
  });

  /// Pool colour, defaulting to a translucent [deep].
  final Color? pool;

  /// Colour at the crest of each stream.
  final Color? lip;

  /// Colour of the moving highlights.
  final Color? fleck;

  /// Where the water lands.
  final Offset foot;

  /// Height of the fall, in pixels of a 32 pixel cell.
  final double drop;

  /// Whether this is a narrow seep.
  final bool narrow;

  /// The size of a cell, in map pixels; the fall is drawn for 32.
  final Size tileSize;

  /// Light streams.
  final Color water;

  /// Dark streams and the pool.
  final Color deep;

  /// Foam and falling flecks.
  final Color foam;

  /// Rock shadow.
  final Color rock;

  /// Rock face.
  final Color rockFace;

  /// Lit rock top.
  final Color rockTop;

  /// Moss on the upper rocks.
  final Color moss;

  /// The area it covers, in map pixels.
  Rect get bounds {
    final double sx = tileSize.width / 32;
    final double sy = tileSize.height / 32;
    return Rect.fromLTWH(foot.dx - 48 * sx, foot.dy - (drop + 24) * sy, 96 * sx, (drop + 36) * sy);
  }

  static final _batch = RectBatch();
  static final _paint = Paint()..isAntiAlias = false;

  /// Paints the waterfall at [time], in seconds.
  void paint(Canvas canvas, double time) {
    canvas
      ..save()
      ..translate(foot.dx, foot.dy)
      ..scale(tileSize.width / 32, tileSize.height / 32);
    final RectBatch batch = _batch;
    final int rockArgb = rock.toARGB32();
    final int faceArgb = rockFace.toARGB32();
    final int topArgb = rockTop.toARGB32();
    final int mossArgb = moss.toARGB32();
    final double gap = narrow ? 11 : 18;
    // Stacks of rock end at the foot, never below it.
    final int stacks = max(1, ((drop - 18) / 18).floor() + 1);
    for (var i = 0; i < stacks * 2; i++) {
      final int side = i.isEven ? 1 : -1;
      final double base = -drop - 4 + i ~/ 2 * 18;
      final double left = side > 0 ? gap - 4 : -gap - 24;
      batch
        ..add(left, base, 27, 22, rockArgb)
        ..add(left + 2, base + 1, 23, 14, faceArgb)
        ..add(left + 3, base + 1, 18, 3, topArgb);
      if (i < 4) {
        batch.add(left, base - 1, 17, 5, mossArgb);
      }
    }
    final int columns = narrow ? 5 : 9;
    final int light = water.toARGB32();
    final int dark = deep.toARGB32();
    final int fleck = this.fleck?.toARGB32() ?? fadeArgb(foam.toARGB32(), .75);
    final int lip = (this.lip ?? Color.lerp(water, foam, .6)!).toARGB32();
    for (var i = 0; i < columns; i++) {
      final double left = (i - columns / 2) * 4;
      final double h = drop - 4 + 6 * sin(3.0 * i);
      batch.add(left, -h, 5, h, i.isEven ? light : dark);
      final double v = (time * 80 + i * 47) % (h - 10);
      batch
        ..add(left + 1, -h + v, 2, 9, fleck)
        ..add(left, -h, 5, 3, lip);
    }
    batch.draw(canvas);
    canvas.drawOval(const Rect.fromLTWH(-29, -8, 58, 14), _paint..color = pool ?? deep.withValues(alpha: .9));
    for (var i = 0; i < 13; i++) {
      final double u = (time * 1.6 + i * .31) % 1;
      canvas.drawOval(Rect.fromLTWH(-28.0 + i * 4, -5 - sin(u * pi) * 6, 9, 8), _paint..color = foam.withValues(alpha: 1 - u * .74));
    }
    canvas.restore();
  }
}
