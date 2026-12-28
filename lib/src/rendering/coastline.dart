import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/field/cells.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/rendering/water_bodies.dart';

/// Colours of a [Coastline], from the widest band to the narrowest.
///
/// Each band is a stroke centred on the shore line: the clip of the water
/// keeps only the wet half of a [foam] band, and the baked terrain shows
/// the dry half of a [bank] band beyond the water.
class CoastStyle {
  /// A coast with its bank and foam bands.
  const CoastStyle({required this.bank, required this.foam, this.flecks, this.spray, this.froth});

  /// Sand with bright surf.
  static const beach = CoastStyle(
    bank: [(24, Color(0x54f6d893)), (19, Color(0xffe6b968)), (14, Color(0xfff6d78e)), (10, Color(0xffffe7ad)), (5, Color(0xfffff1cb))],
    flecks: Color(0xaffffacf),
    foam: [(26, Color(0x6459e7da)), (7, Color(0xc1fffdde))],
    spray: Color(0xcffffffa),
    froth: Color(0xdefff9d8),
  );

  /// A grassy bank with earth at the water line and quieter foam.
  static const meadow = CoastStyle(
    bank: [(24, Color(0x55557937)), (19, Color(0xff7caa49)), (14, Color(0xff53733b)), (10, Color(0xffb7834e)), (5, Color(0xff765742))],
    flecks: Color(0xb8daed83),
    foam: [(16, Color(0x484ed3a8)), (4, Color(0xb2bdecb6))],
    spray: Color(0x9de4ffe2),
  );

  /// Dark rock, for volcanic or rocky shores.
  static const rock = CoastStyle(
    bank: [(24, Color(0x54342a2c)), (19, Color(0xff735453)), (14, Color(0xffa87d66)), (10, Color(0xff593f48)), (5, Color(0xff44343d))],
    flecks: Color(0x99ecb181),
    foam: [(16, Color(0x484ed3a8)), (4, Color(0xb2bdecb6))],
  );

  /// Bank strokes as (width in pixels at 32 pixels per cell, colour).
  final List<(double, Color)> bank;

  /// Foam strokes as (width, colour), clipped to the water.
  final List<(double, Color)> foam;

  /// Small marks on the dry side, or null for none.
  final Color? flecks;

  /// Droplets on the wet side, or null for none.
  final Color? spray;

  /// Broken surf just off the line, or null for none.
  final Color? froth;
}

/// One shore outline that drives the baked bank, the water mask and the
/// foam, so the three always meet.
///
/// Build it from the collision grid with [Coastline.of], or from an
/// authored polygon with [Coastline.polygon] for a shore that does not
/// follow cell edges.
class Coastline {
  /// A coastline from a closed [water] mask and its open [rim], the part of
  /// the outline that touches land.
  Coastline(this.water, this.rim, {this.unit = 1});

  // Sampling the outline is the costly part. Do it on first use, and only
  // for the details a style asks for.
  void _sampleMarks() {
    for (final PathMetric m in rim.computeMetrics()) {
      for (double d = 2; d < m.length; d += 4 * unit) {
        final Tangent t = m.getTangentForOffset(d)!;
        final Offset p = t.position;
        // The normal points to the right of the tracing direction.
        final n = Offset(-t.vector.dy, t.vector.dx);
        final double s = sin(p.dx * 17 + p.dy * 23);
        if (s < .3) {
          _sprayPath.addOval(Rect.fromCenter(center: p + n * (4 + s * 4) * unit, width: 5 * unit, height: 2 * unit));
        }
        if (s > -.65) {
          _flecksPath.addRect(Rect.fromCenter(center: p - n * (5 + s * 2) * unit, width: (3 + s) * unit, height: 2 * unit));
        }
      }
    }
  }

  Path _sampleFroth() {
    final froth = Path();
    for (final PathMetric m in rim.computeMetrics()) {
      for (double d = 2; d < m.length; d += 3 * unit) {
        if (sin(d * .51) <= 0) {
          continue;
        }
        final Tangent t = m.getTangentForOffset(d)!;
        final Offset v = t.position + Offset(-t.vector.dy, t.vector.dx) * (2 + sin(d * .07) * 1.5 + cos(d * .33)) * unit;
        froth.addOval(Rect.fromCenter(center: v, width: 4 * unit, height: 3 * unit));
      }
    }
    return froth;
  }

  /// The coast of [bodies], traced along the cell edges with a [bevel]
  /// cut in each turn. Edges against a [hardBank], such as a quay, and the
  /// map boundary stay straight and carry no bank or foam.
  factory Coastline.of(WaterBodies bodies, {double bevel = .1875, bool Function(Cell land)? hardBank}) {
    final ({Path rim, Path water}) c = bodies.contour(bevel: bevel, hardBank: hardBank);
    return Coastline(c.water, c.rim, unit: bodies.tileSize.width / 32);
  }

  /// An authored shore through [points], in map pixels, with each turn cut
  /// by up to [cut] pixels. With [open], the outline from the first to the
  /// last point is the shore, and [closing] points, if any, close the water
  /// mask without a bank, for example along the map edge.
  factory Coastline.polygon(List<Offset> points, {double cut = 9, bool open = false, List<Offset> closing = const [], double unit = 1}) {
    if (points.length < (open ? 2 : 3)) {
      throw ArgumentError.value(points.length, 'points', 'Too few points for a shore');
    }
    final rim = Path();
    final int n = points.length;
    for (var i = 0; i < n; i++) {
      final Offset p = points[i];
      final bool end = open && (i == 0 || i == n - 1);
      if (end || cut <= 0) {
        i == 0 ? rim.moveTo(p.dx, p.dy) : rim.lineTo(p.dx, p.dy);
        continue;
      }
      final Offset a = points[(i - 1) % n] - p;
      final Offset b = points[(i + 1) % n] - p;
      final double k = min(cut, min(a.distance, b.distance) * .5).floorToDouble();
      final Offset entry = p + a * (k / a.distance);
      final Offset exit = p + b * (k / b.distance);
      i == 0 ? rim.moveTo(entry.dx, entry.dy) : rim.lineTo(entry.dx, entry.dy);
      rim.lineTo(exit.dx, exit.dy);
    }
    if (!open) {
      rim.close();
    }
    final water = Path.from(rim);
    for (final Offset p in closing) {
      water.lineTo(p.dx, p.dy);
    }
    water.close();
    return Coastline(water, rim, unit: unit);
  }

  /// The water, closed, in map pixels. Clip the animated surface to it.
  final Path water;

  /// The shore line touching land, open where the water meets a quay or
  /// another map.
  final Path rim;

  /// Map pixels per pixel of a 32 pixel cell.
  final double unit;

  final Path _sprayPath = Path();
  final Path _flecksPath = Path();
  bool _sampled = false;
  late final Path _froth = _sampleFroth();

  Path get _spray {
    if (!_sampled) {
      _sampled = true;
      _sampleMarks();
    }
    return _sprayPath;
  }

  Path get _flecks {
    _spray;
    return _flecksPath;
  }

  final _pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..isAntiAlias = false;

  /// Paints the dry bank into the baked terrain, under the water. [clip],
  /// if given, keeps the bank off areas such as planks.
  void paintBank(Canvas canvas, CoastStyle style, {Path? clip}) {
    canvas.save();
    if (clip != null) {
      canvas.clipPath(clip, doAntiAlias: false);
    }
    _pen.style = PaintingStyle.stroke;
    for (final (double width, Color color) in style.bank) {
      canvas.drawPath(
        rim,
        _pen
          ..strokeWidth = width * unit
          ..color = color,
      );
    }
    if (style.flecks case final Color color?) {
      canvas.drawPath(
        _flecks,
        _pen
          ..style = PaintingStyle.fill
          ..color = color,
      );
    }
    canvas.restore();
  }

  /// Paints the foam over the animated water, clipped to [water]. [time]
  /// makes the surf breathe; leave it at zero for a still shore.
  void paintFoam(Canvas canvas, CoastStyle style, {double time = 0}) {
    canvas
      ..save()
      ..clipPath(water, doAntiAlias: false);
    final double swell = 1 + .12 * sin(time * 1.7);
    _pen.style = PaintingStyle.stroke;
    for (final (double width, Color color) in style.foam) {
      canvas.drawPath(
        rim,
        _pen
          ..strokeWidth = width * unit * swell
          ..color = color,
      );
    }
    _pen.style = PaintingStyle.fill;
    if (style.spray case final Color color?) {
      canvas.drawPath(_spray, _pen..color = color.withValues(alpha: color.a * (.8 + .2 * sin(time * 2.3))));
    }
    if (style.froth case final Color color?) {
      canvas.drawPath(_froth, _pen..color = color);
    }
    canvas.restore();
  }
}

/// Colours of [Shallows].
class ShallowStyle {
  /// A shelf of light water along the banks.
  const ShallowStyle({
    this.shelf = const Color(0x0096e7ad),
    this.width = 38,
    this.stone = const Color(0xc3457379),
    this.cap = const Color(0xbfafc9a9),
    this.shadow = const Color(0x60315663),
    this.glint = const Color(0xbcdcfff6),
    this.quayShadow = const Color(0x4a102830),
  });

  /// Salt water: a wider, greener shelf and sandy stones.
  static const sea = ShallowStyle(shelf: Color(0x0080fada), width: 48, cap: Color(0xc0e2c697));

  /// The tint of the shelf; its alpha is ignored.
  final Color shelf;

  /// Width of the widest shelf stroke, at 32 pixels per cell.
  final double width;

  /// Pebble body.
  final Color stone;

  /// The dry facet of a pebble.
  final Color cap;

  /// Shadow under a pebble.
  final Color shadow;

  /// Light along the base of a pebble.
  final Color glint;

  /// Shade cast by a quay onto the water.
  final Color quayShadow;
}

/// The shallow shelf along banks, pebbles below the surface and the shade
/// of quays, painted over the water under the same clip.
class Shallows {
  /// The shallows of [bodies]. With a [coast], the shelf follows its
  /// bevelled rim; otherwise it follows the cell edges. [quay] marks land
  /// cells that are decks: their water gets a shadow and no shelf. [stony]
  /// gives the chance, from 0 to 1, of pebbles against a land cell.
  Shallows(WaterBodies bodies, {Coastline? coast, bool Function(Cell land)? quay, double Function(Cell land)? stony, int seed = 0}) {
    final double tw = bodies.tileSize.width;
    final double th = bodies.tileSize.height;
    unit = tw / 32;
    if (coast != null) {
      _rim.addPath(coast.rim, Offset.zero);
    }
    final Rect all = Rect.fromLTWH(0, 0, bodies.width * tw, bodies.height * th);
    for (final (Cell p, Facing d, Cell land) in bodies.shore(all)) {
      final double x = p.x * tw + tw / 2 + d.x * tw / 2;
      final double y = p.y * th + th / 2 + d.y * th / 2;
      if (quay?.call(land) ?? false) {
        _quays.add(p);
        _quayEdges.add(switch (d) {
          Facing.up => Rect.fromLTWH(p.x * tw, p.y * th, tw, 6 * unit),
          Facing.down => Rect.fromLTWH(p.x * tw, (p.y + 1) * th - 3 * unit, tw, 3 * unit),
          Facing.left => Rect.fromLTWH(p.x * tw, p.y * th, 4 * unit, th),
          Facing.right => Rect.fromLTWH((p.x + 1) * tw - 4 * unit, p.y * th, 4 * unit, th),
        });
        continue;
      }
      if (coast == null) {
        _fringe
          ..moveTo(x - tw / 2 * d.y, y - th / 2 * d.x)
          ..lineTo(x + tw / 2 * d.y, y + th / 2 * d.x);
      }
      final double chance = stony?.call(land) ?? 0;
      final int hash = cellHash(p.x, p.y, seed, d.index);
      if (chance <= 0 || (hash % 1000) / 1000 >= chance) {
        continue;
      }
      final double u = x - d.x * 15 * unit + d.y * (hash % 9 - 4) * unit;
      final double v = y - d.y * 15 * unit + d.x * (hash % 9 - 4) * unit;
      _pebble(u, v, (4 + hash % 3) * unit);
      _pebble(u + (8 * d.y - 4 * d.x) * unit, v + (8 * d.x - 4 * d.y) * unit, 2 * unit);
    }
    _rim.addPath(_fringe, Offset.zero);
  }

  /// Map pixels per pixel of a 32 pixel cell.
  late final double unit;

  final _quays = <Cell>{};
  final _quayEdges = <Rect>[];
  final _rim = Path();
  final _fringe = Path();
  final _shadow = Path();
  final _stone = Path();
  final _cap = Path();
  final _glint = Path();

  /// The water cells next to a quay.
  Set<Cell> get quays => Set.unmodifiable(_quays);

  void _pebble(double x, double y, double r) {
    final center = Offset(x, y);
    _shadow.addOval(Rect.fromCenter(center: center.translate(unit, 2 * unit), width: r * 2 + 4 * unit, height: r + 3 * unit));
    _stone.addOval(Rect.fromCenter(center: center, width: r * 2, height: r + unit));
    _cap.addOval(Rect.fromCenter(center: center.translate(-unit, -unit), width: r * 1.6, height: r * .72));
    _glint.addRect(Rect.fromLTWH(x - r - unit, y + unit, r + 2 * unit, unit));
  }

  /// Paints the shelf, pebbles and quay shade. Clip to the water first:
  /// the strokes lie across the edge and only their wet half should show.
  void paint(Canvas canvas, [ShallowStyle style = const ShallowStyle()]) {
    final pen = Paint()
      ..isAntiAlias = false
      ..style = PaintingStyle.stroke;
    final Color tint = style.shelf.withValues(alpha: 0);
    for (final (double width, double alpha, Path path) in [(style.width, .14, _rim), (29.0, .14, _rim), (19.0, .22, _fringe)]) {
      canvas.drawPath(
        path,
        pen
          ..strokeWidth = width * unit
          ..color = tint.withValues(alpha: alpha),
      );
    }
    pen.style = PaintingStyle.fill;
    for (final Rect r in _quayEdges) {
      canvas.drawRect(r, pen..color = style.quayShadow);
    }
    canvas.drawPath(_shadow, pen..color = style.shadow);
    canvas.drawPath(_stone, pen..color = style.stone);
    canvas.drawPath(_cap, pen..color = style.cap);
    canvas.drawPath(_glint, pen..color = style.glint);
  }
}
