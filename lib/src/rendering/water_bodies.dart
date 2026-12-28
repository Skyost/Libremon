import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:libremon/src/effects/effect_shaders.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/rendering/rect_batch.dart';

/// The water of a map, as one shape, so its animated surface is drawn in a
/// single pass and ripples stay continuous across tile boundaries.
///
/// The shape is built once from the water cells: contiguous cells of a row
/// merge into one run, and with [roundness] the outer corners of the shore
/// are rounded.
class WaterBodies {
  /// The water cells of a [width] × [height] map, given by [isWater].
  WaterBodies(this.width, this.height, this.isWater, {this.tileSize = const Size.square(32), this.roundness = 0});

  /// Width of the map, in cells.
  final int width;

  /// Height of the map, in cells.
  final int height;

  /// Whether a cell holds water.
  final bool Function(Cell cell) isWater;

  /// The size of a cell, in map pixels.
  final Size tileSize;

  /// Radius of the outer shore corners, as a share of a cell, from 0 to .5.
  final double roundness;

  /// The water, in map pixels.
  late final Path shape = _build();

  // The topology is immutable for a map, just like the clipped shape.
  // Store half-open runs and their exposed sides in row order.
  late final List<List<(int, int)>> _runs = List.generate(height, _scanRow, growable: false);
  late final List<List<(Cell, Facing, Cell)>> _banks = List.generate(height, _scanBanks, growable: false);
  final _foam = RectBatch();

  List<(int, int)> _scanRow(int y) {
    final runs = <(int, int)>[];
    int? start;
    for (var x = 0; x < width; x++) {
      if (isWater(Cell(x, y))) {
        start ??= x;
      } else if (start != null) {
        runs.add((start, x));
        start = null;
      }
    }
    if (start != null) {
      runs.add((start, width));
    }
    return runs;
  }

  List<(Cell, Facing, Cell)> _scanBanks(int y) {
    final banks = <(Cell, Facing, Cell)>[];
    for (final (start, end) in _runs[y]) {
      for (var x = start; x < end; x++) {
        final Cell p = Cell(x, y);
        for (final Facing f in banksAt(p, includeBoundary: true)) {
          banks.add((p, f, p + f.delta));
        }
      }
    }
    return banks;
  }

  Path _build() {
    final double tw = tileSize.width;
    final double th = tileSize.height;
    final path = Path();
    final r = Radius.elliptical(tw * roundness, th * roundness);
    for (var y = 0; y < height; y++) {
      for (final (start, end) in _runs[y]) {
        final bool left = start > 0 && roundness > 0;
        final bool right = end < width && roundness > 0;
        if (!left && !right) {
          path.addRect(Rect.fromLTWH(start * tw, y * th, (end - start) * tw, th));
          continue;
        }
        // Only the two ends of a run can have an exposed outer corner.
        bool dry(int x, int row) => row >= 0 && row < height && !isWater(Cell(x, row));
        path.addRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(start * tw, y * th, (end - start) * tw, th),
            topLeft: left && dry(start, y - 1) ? r : Radius.zero,
            topRight: right && dry(end - 1, y - 1) ? r : Radius.zero,
            bottomLeft: left && dry(start, y + 1) ? r : Radius.zero,
            bottomRight: right && dry(end - 1, y + 1) ? r : Radius.zero,
          ),
        );
      }
    }
    return path;
  }

  bool _inside(Cell p) => p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;

  /// Whether the map has any water.
  bool get isEmpty => shape.getBounds().isEmpty;

  /// The runs of water cells in each row within [view], in map pixels, to
  /// clip sprite reflections to the water.
  List<Rect> rows(Rect view) {
    final double tw = tileSize.width;
    final double th = tileSize.height;
    final out = <Rect>[];
    final int x0 = max(0, (view.left / tw).floor());
    final int x1 = min(width, (view.right / tw).ceil());
    for (int y = max(0, (view.top / th).floor()); y < min(height, (view.bottom / th).ceil()); y++) {
      for (final (start, end) in _runs[y]) {
        if (start >= x1) {
          break;
        }
        final int left = max(start, x0);
        final int right = min(end, x1);
        if (left < right) {
          out.add(Rect.fromLTWH(left * tw, y * th, (right - left) * tw, th));
        }
      }
    }
    return out;
  }

  /// Paints the animated surface clipped to the water, once for the whole
  /// [view], in map pixels. [vortex] adds a whirlpool. [clip] replaces
  /// [shape], for example with the bevelled water of a coastline.
  void paint(
    Canvas canvas,
    EffectShaders effects, {
    required double time,
    required Rect view,
    double daylight = 1,
    double rain = 0,
    Offset? vortex,
    double vortexRadius = 0,
    Offset splash = Offset.zero,
    double splashAge = 1,
    double splashStrength = 0,
    Path? clip,
  }) {
    final Path mask = clip ?? shape;
    final Rect area = mask.getBounds().intersect(view);
    if (area.isEmpty || area.width <= 0 || area.height <= 0) {
      return;
    }
    canvas
      ..save()
      ..clipPath(mask, doAntiAlias: false);
    effects.water(
      canvas,
      area,
      time: time,
      phaseOrigin: area.topLeft,
      daylight: daylight,
      rain: rain,
      vortex: vortex,
      vortexRadius: vortexRadius,
      splash: splash,
      splashAge: splashAge,
      splashStrength: splashStrength,
    );
    canvas.restore();
  }

  /// Edges facing dry land from a water cell. A map that owns its own
  /// closed coastline can request the outer boundary as well.
  Iterable<Facing> banksAt(Cell water, {bool includeBoundary = false}) sync* {
    for (final Facing f in Facing.values) {
      final Cell land = water + f.delta;
      if (_inside(land) ? !isWater(land) : includeBoundary) {
        yield f;
      }
    }
  }

  /// The visible shore: each water cell in [view] with the sides that touch
  /// land, and the land cell beyond each side.
  /// With [includeBoundary], the returned land may be on a neighbouring map.
  Iterable<(Cell water, Facing side, Cell land)> shore(Rect view, {bool includeBoundary = false}) sync* {
    final double tw = tileSize.width;
    final double th = tileSize.height;
    final int left = (view.left / tw).floor();
    final int right = (view.right / tw).ceil();
    final int bottom = min(height, (view.bottom / th).ceil());
    for (int y = max(0, (view.top / th).floor()); y < bottom; y++) {
      for (final (Cell, Facing, Cell) edge in _banks[y]) {
        if (edge.$1.x >= right) {
          break;
        }
        if (edge.$1.x >= left && (includeBoundary || _inside(edge.$3))) {
          yield edge;
        }
      }
    }
  }

  /// Trace the perimeter of each body once. The closed [Path] for the
  /// water and the open one for foam share every corner. [bevel] is a
  /// fraction of a tile. Edges against a [hardBank] or another map stay
  /// straight and carry no foam. Islands are holes in the water mask.
  ({Path water, Path rim}) contour({double bevel = .25, bool Function(Cell land)? hardBank}) {
    if (!bevel.isFinite || bevel < 0 || bevel > .5) {
      throw ArgumentError.value(bevel, 'bevel');
    }
    final double tw = tileSize.width;
    final double th = tileSize.height;
    final water = Path();
    final rim = Path();
    // Each edge starts at a corner of the grid and runs in one of four
    // directions: right, down, left, up. Bits of one byte per corner mark
    // the edges left to trace, and [order] keeps the order they were found.
    const dx = [1, 0, -1, 0];
    const dy = [0, 1, 0, -1];
    final int cw = width + 1;
    final edges = Uint8List(cw * (height + 1));
    final hard = Uint8List(edges.length);
    final order = <int>[];
    final bounds = Rect.fromLTWH(0, 0, width * tw, height * th);
    for (final (p, f, land) in shore(bounds, includeBoundary: true)) {
      final int sx = p.x + (1 + f.x + f.y) ~/ 2;
      final int sy = p.y + (1 + f.y - f.x) ~/ 2;
      // The edge runs along (-f.y, f.x).
      final int d = switch ((-f.y, f.x)) {
        (1, 0) => 0,
        (0, 1) => 1,
        (-1, 0) => 2,
        _ => 3,
      };
      final int c = sy * cw + sx;
      if (edges[c] & (1 << d) == 0) {
        edges[c] |= 1 << d;
        order.add(c * 4 + d);
      }
      if (_inside(land) && (hardBank?.call(land) ?? false)) {
        hard[c] |= 1 << d;
      }
    }
    bool boundary(int x, int y) => x == 0 || y == 0 || x == width || y == height;
    bool seam(int ax, int ay, int bx, int by) => (ax == bx && (ax == 0 || ax == width)) || (ay == by && (ay == 0 || ay == height));

    var cursor = 0;
    while (true) {
      while (cursor < order.length && edges[order[cursor] >> 2] & (1 << (order[cursor] & 3)) == 0) {
        cursor++;
      }
      if (cursor == order.length) {
        break;
      }
      final int first = order[cursor];
      int c = first >> 2;
      int d = first & 3;
      int px = c % cw;
      int py = c ~/ cw;
      water.moveTo(tw * (px + .5 * dx[d]), th * (py + .5 * dy[d]));
      do {
        edges[c] &= ~(1 << d);
        final int qx = px + dx[d];
        final int qy = py + dy[d];
        final int qc = qy * cw + qx;
        // Right first keeps two ponds meeting at one vertex separate.
        var next = -1;
        for (final int v in [(d + 1) & 3, d, (d + 3) & 3]) {
          if (edges[qc] & (1 << v) != 0 || qc * 4 + v == first) {
            next = v;
            break;
          }
        }
        if (next < 0) {
          throw StateError('Open shore at ($qx, $qy)');
        }
        final double ax = tw * (px + .5 * dx[d]);
        final double ay = th * (py + .5 * dy[d]);
        final double bx = tw * (qx + .5 * dx[next]);
        final double by = th * (qy + .5 * dy[next]);
        final double kx = tw * qx;
        final double ky = th * qy;
        // Keep the water mask square at wharves and end the foam at the bank.
        final bool incoming = seam(px, py, qx, qy) || hard[c] & (1 << d) != 0;
        final bool outgoing = seam(qx, qy, qx + dx[next], qy + dy[next]) || hard[qc] & (1 << next) != 0;
        if (!incoming) {
          rim.moveTo(ax, ay);
        }
        if (!boundary(qx, qy) && d != next && !incoming && !outgoing) {
          // A short cut in each corner, with the same end points for
          // the surf mask and the line of dry sand or grass.
          final double ux = kx - dx[d] * tw * bevel;
          final double uy = ky - dy[d] * th * bevel;
          final double vx = kx + dx[next] * tw * bevel;
          final double vy = ky + dy[next] * th * bevel;
          for (final outline in [water, rim]) {
            outline
              ..lineTo(ux, uy)
              ..lineTo(vx, vy)
              ..lineTo(bx, by);
          }
        } else {
          water
            ..lineTo(kx, ky)
            ..lineTo(bx, by);
          if (!incoming) {
            rim.lineTo(kx, ky);
          }
          if (!outgoing) {
            if (incoming) {
              rim.moveTo(kx, ky);
            }
            rim.lineTo(bx, by);
          }
        }
        px = qx;
        py = qy;
        c = qc;
        d = next;
      } while (c * 4 + d != first);
      water.close();
    }
    return (water: water, rim: rim);
  }

  /// Animated foam along the shore. [foam] gives its colour for the land
  /// beyond, or null for no foam, for example sand gets bright foam and a
  /// cliff none. [strength] scales the waves.
  void paintFoam(Canvas canvas, {required double time, required Rect view, required Color? Function(Cell land) foam, double strength = 1}) {
    final double tw = tileSize.width;
    final double th = tileSize.height;
    final double unit = tw / 32;
    final RectBatch batch = _foam;
    for (final (p, f, land) in shore(view)) {
      final Color? color = foam(land);
      if (color == null) {
        continue;
      }
      final int argb = color.toARGB32();
      final double alpha = color.a;
      final horizontal = f.y != 0;
      final double u = p.x * tw + (f.x > 0 ? tw : 0);
      final double v = p.y * th + (f.y > 0 ? th : 0);
      for (var j = 0; j < 4; j++) {
        final double k = j * (horizontal ? tw : th) / 4;
        final double wave = sin(time * 1.72 + ((horizontal ? u : v) + k) * .078 / unit);
        final double depth = (2 + 1.6 * wave * strength).abs() * unit;
        final int shade = fadeArgb(argb | 0xff000000, alpha * (.55 + .3 * wave));
        switch (f) {
          case Facing.up:
            batch.add(u + k, v, tw / 4, depth, shade);
          case Facing.down:
            batch.add(u + k, v - depth, tw / 4, depth, shade);
          case Facing.left:
            batch.add(u, v + k, depth, th / 4, shade);
          case Facing.right:
            batch.add(u - depth, v + k, depth, th / 4, shade);
        }
      }
    }
    batch.draw(canvas);
  }
}

/// Visible water runs in screen space, grouped by the height of their top
/// edge. Clear once per frame before adding runs from each visible map.
class ReflectionRows extends Iterable<Rect> {
  static const _stride = 64;
  final _bins = <int, List<Rect>>{};
  double _height = 0;

  @override
  Iterator<Rect> get iterator => _bins.values.expand((rows) => rows).iterator;

  @override
  bool get isEmpty => _bins.isEmpty;

  /// Adds a horizontal run, ignoring empty clipped regions.
  void add(Rect row) {
    if (row.isEmpty) {
      return;
    }
    _height = max(_height, row.height);
    (_bins[(row.top / _stride).floor()] ??= []).add(row);
  }

  /// Clears the projected runs.
  void clear() {
    _bins.clear();
    _height = 0;
  }

  /// A clip for the reflected sprite, or null when it falls on dry land.
  Path? clipFor(Rect bounds) {
    if (isEmpty || bounds.isEmpty) {
      return null;
    }
    Path? path;
    final int last = (bounds.bottom / _stride).floor();
    for (int i = ((bounds.top - _height) / _stride).floor(); i <= last; i++) {
      final List<Rect>? rows = _bins[i];
      if (rows == null) {
        continue;
      }
      for (final Rect row in rows) {
        if (row.overlaps(bounds)) {
          (path ??= Path()).addRect(row);
        }
      }
    }
    return path;
  }
}
