import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:libremon/src/field/cells.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/segments.dart';
import 'package:libremon/src/rendering/rect_batch.dart';

/// The tones of a rock face, from shadow to highlight, with the gravel of
/// the floor and the colour of its veins.
class RockPalette {
  /// A palette of rock tones.
  const RockPalette({
    required this.dark,
    required this.face,
    required this.bed,
    required this.edge,
    this.soil = const Color(0xff9a8a78),
    this.gem = const Color(0xff8adfe0),
    this.shade = const Color(0x380d152e),
  });

  /// Grey granite.
  static const granite = RockPalette(dark: Color(0xff3c3d4a), face: Color(0xff6f6f7c), bed: Color(0xff5a5a68), edge: Color(0xffa8a8b2), soil: Color(0xffa37e6d));

  /// Warm sandstone.
  static const sandstone = RockPalette(dark: Color(0xff5c3d2e), face: Color(0xffb0835a), bed: Color(0xff936a48), edge: Color(0xffe2bf8a), soil: Color(0xffc9a477), gem: Color(0xffffca64));

  /// Blue ice.
  static const ice = RockPalette(dark: Color(0xff3d5a7a), face: Color(0xff8fb8d8), bed: Color(0xff6f98bc), edge: Color(0xffe4f6ff), soil: Color(0xffa9d6ec), gem: Color(0xffe4f6ff));

  /// Pale limestone with teal veins.
  static const limestone = RockPalette(
    dark: Color(0xff232037),
    face: Color(0xff936f68),
    bed: Color(0xff514259),
    edge: Color(0xffe6be8d),
    soil: Color(0xffc0a37c),
    gem: Color(0xff71e3d4),
  );

  /// Damp stone, green with moss.
  static const mossy = RockPalette(
    dark: Color(0xff192937),
    face: Color(0xff657969),
    bed: Color(0xff354956),
    edge: Color(0xffb6b677),
    soil: Color(0xff9b956c),
    gem: Color(0xff94f8c5),
  );

  /// Dark volcanic rock with glowing veins.
  static const volcanic = RockPalette(
    dark: Color(0xff15162b),
    face: Color(0xff734050),
    bed: Color(0xff35253c),
    edge: Color(0xffc77755),
    soil: Color(0xff896259),
    gem: Color(0xffff8842),
  );

  /// Red canyon rock.
  static const canyon = RockPalette(
    dark: Color(0xff1d1524),
    face: Color(0xff7e4c45),
    bed: Color(0xff402c3f),
    edge: Color(0xffd99054),
    soil: Color(0xffad7555),
    gem: Color(0xffffca64),
  );

  /// Blue-grey mountain rock.
  static const alpine = RockPalette(
    dark: Color(0xff161f36),
    face: Color(0xff66768a),
    bed: Color(0xff334362),
    edge: Color(0xffc7d7e3),
    soil: Color(0xff91a0b0),
    gem: Color(0xffabe7ff),
  );

  /// Bright chalk.
  static const chalk = RockPalette(
    dark: Color(0xff20243b),
    face: Color(0xff678e99),
    bed: Color(0xff35496b),
    edge: Color(0xffffedcd),
    soil: Color(0xffb1b5a4),
    gem: Color(0xffc8f4ff),
  );

  /// Warm clay, for burrows and tunnels.
  static const clay = RockPalette(
    dark: Color(0xff321f2a),
    face: Color(0xff9d613f),
    bed: Color(0xff633932),
    edge: Color(0xffe9a251),
    soil: Color(0xffd69b61),
    gem: Color(0xffffba57),
  );

  /// Violet stone with pink crystals.
  static const amethyst = RockPalette(
    dark: Color(0xff1d1738),
    face: Color(0xff806395),
    bed: Color(0xff423565),
    edge: Color(0xffd4a8d1),
    soil: Color(0xffaa8eac),
    gem: Color(0xffffb7e5),
  );

  /// Deep blue stone.
  static const sapphire = RockPalette(
    dark: Color(0xff0c193a),
    face: Color(0xff41659e),
    bed: Color(0xff293d66),
    edge: Color(0xff8ccccd),
    soil: Color(0xff728aa6),
    gem: Color(0xff78edff),
  );

  /// Basalt columns.
  static const basalt = RockPalette(
    dark: Color(0xff15162a),
    face: Color(0xff66505c),
    bed: Color(0xff322c40),
    edge: Color(0xffac8272),
    soil: Color(0xff957577),
    gem: Color(0xfff5bd6f),
  );

  /// Snow-covered rock.
  static const glacier = RockPalette(
    dark: Color(0xff142344),
    face: Color(0xff5b90b2),
    bed: Color(0xff30446f),
    edge: Color(0xffe1ffff),
    soil: Color(0xffa9d6ec),
    gem: Color(0xff8deaff),
  );

  /// Wet coastal rock.
  static const fjord = RockPalette(
    dark: Color(0xff102436),
    face: Color(0xff3c7289),
    bed: Color(0xff29445c),
    edge: Color(0xffacd7cd),
    soil: Color(0xff7eacbf),
    gem: Color(0xff9ceaff),
  );

  /// Dark slate.
  static const slate = RockPalette(
    dark: Color(0xff15152a),
    face: Color(0xff454667),
    bed: Color(0xff2a3046),
    edge: Color(0xff9796c2),
    soil: Color(0xff827a89),
    gem: Color(0xff83deea),
  );

  /// Sea cave rock.
  static const reef = RockPalette(
    dark: Color(0xff17213c),
    face: Color(0xff56628d),
    bed: Color(0xff33395b),
    edge: Color(0xff90becb),
    soil: Color(0xff8c88a0),
    gem: Color(0xffa4d6ff),
  );

  /// Every built-in palette by name, for tools and debug menus.
  static const Map<String, RockPalette> all = {
    'granite': granite,
    'sandstone': sandstone,
    'ice': ice,
    'limestone': limestone,
    'mossy': mossy,
    'volcanic': volcanic,
    'canyon': canyon,
    'alpine': alpine,
    'chalk': chalk,
    'clay': clay,
    'amethyst': amethyst,
    'sapphire': sapphire,
    'basalt': basalt,
    'glacier': glacier,
    'fjord': fjord,
    'slate': slate,
    'reef': reef,
  };

  /// Deepest shadow, under overhangs.
  final Color dark;

  /// The lit face.
  final Color face;

  /// Bedding planes between strata.
  final Color bed;

  /// Sunlit edges.
  final Color edge;

  /// Gravel on the floor.
  final Color soil;

  /// Veins and crystals.
  final Color gem;

  /// The penumbra cast on the floor below a ledge.
  final Color shade;
}

/// Procedural relief for cliffs and cave walls: irregular strata that
/// follow the rock cells, painted once into a baked map.
///
/// The playable edge keeps its footprint: the strata above a ledge recede
/// into the rock behind it, and the toe stays within its cell, so a ladder
/// or an opening keeps its exact position.
class RockRelief {
  /// Relief for a [width] × [height] map, where [rock] marks the wall cells
  /// and [open] the cells one can see the rock from, such as floor and
  /// water. [reserved] keeps cells such as doors or ladders untouched.
  RockRelief(this.width, this.height, {required this.rock, required this.open, this.reserved, this.tileSize = const Size.square(32), this.seed = 0});

  /// Width of the map, in cells.
  final int width;

  /// Height of the map, in cells.
  final int height;

  /// Whether a cell is rock.
  final bool Function(Cell cell) rock;

  /// Whether a cell is open ground or water in front of the rock.
  final bool Function(Cell cell) open;

  /// Cells to leave as they are.
  final bool Function(Cell cell)? reserved;

  /// The size of a cell, in map pixels.
  final Size tileSize;

  /// Varies the strata between maps.
  final int seed;

  bool _inside(Cell p) => p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;
  bool _wall(Cell p) => _inside(p) && rock(p) && !(reserved?.call(p) ?? false);
  bool _open(Cell p) => _inside(p) && open(p);

  /// Whether [p] is a wall with open ground just below: a ledge facing the
  /// camera.
  bool exposed(Cell p) => _wall(p) && _open(p + Facing.down.delta);

  /// Runs of [exposed] cells in each row, as (first, last, row).
  Iterable<(int, int, int)> ledges() sync* {
    for (final (:first, :length) in cellRuns(width, height, exposed)) {
      yield (first.x, first.x + length - 1, first.y);
    }
  }

  final _pen = Paint()..isAntiAlias = false;

  /// Paints the relief on [canvas], in map pixels. With [cold], frost
  /// highlights and icicles hang from the crests. With [tall], a ledge with
  /// two rows of rock above it gets a higher crest. [region], in cells,
  /// limits the work: a ledge is painted with the region holding its first
  /// cell, so splitting a map over several frames gives the same result.
  void paint(Canvas canvas, RockPalette palette, {bool cold = false, bool tall = true, Rectangle<int>? region}) {
    final Rectangle<int> cells = cellBounds(width, height, region);
    final int x0 = cells.left;
    final int y0 = cells.top;
    final int x1 = cells.left + cells.width;
    final int y1 = cells.top + cells.height;
    final _Tones tones = _Tones.of(palette);
    canvas
      ..save()
      ..scale(tileSize.width / 32, tileSize.height / 32);
    for (final (int first, int last, int row) in ledges()) {
      if (first < x0 || first >= x1 || row < y0 || row >= y1) {
        continue;
      }
      final double l = first * 32.0;
      final double d = (last - first + 1) * 32.0;
      final double r = l + d;
      final double t = row * 32.0;
      final double bottom = t + 32;
      // Taper the penumbra at both ends of a ledge.
      for (var j = 0; j < 4; j++) {
        final double cut = min(d / 3, 2 + j * 3.0);
        _facet(canvas, palette.shade, [
          Offset(l, bottom - 1),
          Offset(r, bottom - 1),
          Offset(r - cut, bottom + 4 + j * 3),
          Offset(l + d * 2 / 3, bottom + 6 + j * 4),
          Offset(l + cut, bottom + 4 + j * 3),
        ]);
      }
      for (int x = first; x <= last; x++) {
        final bool above = _wall(Cell(x, row - 1));
        final bool high = tall && above && _wall(Cell(x, row - 2));
        final int k = cellHash(x, row, seed);
        final double u = x * 32.0;
        final int crest = !above ? 0 : (high ? 38 : 13) + k % 14;
        // Staggered shelves recede into the rock above the ledge.
        if (crest > 0) {
          _crag(canvas, palette, u, t - crest, 32, crest + 13.0, k % 13, cold);
        }
        if (k % 4 != 0 || !above) {
          final double a = 9.0 + (k % 19) % 12;
          _crag(canvas, palette, u, t + 16, a, 15, k % 19, cold);
          _crag(canvas, palette, u + a - 2, t + 13, 34 - a, 18, (k + 5) % 19, cold);
        }
        if (high && k % 4 == 0) {
          _crag(canvas, palette, u + 7, t - crest + 8, 18, crest + 22.0, k, cold);
        }
        if (cold && above && k % 5 < 3) {
          for (var j = 0; j < 3; j++) {
            final double a = u + 4 + j * 10 + cellHash(x, row, seed, j + 1) % 4;
            final double b = t - crest + 3 + k % 6;
            final double n = 4.0 + cellHash(x, row, seed, j + 7) % (crest + 3);
            _facet(canvas, palette.dark, [Offset(a - 3, b), Offset(a + 5, b), Offset(a + 1, b + n + 3)]);
            _facet(canvas, palette.edge, [Offset(a - 3, b), Offset(a + 4, b), Offset(a, b + n)]);
          }
        }
      }
    }
    // Break the line of upright walls with facets cut at different angles.
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final Cell p = Cell(x, y);
        if (!_wall(p)) {
          continue;
        }
        final int k = cellHash(x, y, seed, 101);
        for (final sign in const [-1, 1]) {
          if (!_open(Cell(x + sign, y))) {
            continue;
          }
          canvas
            ..save()
            ..translate(32.0 * x + (sign < 0 ? 0 : 32), 32.0 * y);
          if (sign > 0) {
            canvas.scale(-1, 1);
          }
          final double mid = 9.0 + k % 17;
          _facet(canvas, palette.dark, [Offset.zero, const Offset(9, 0), Offset(14, mid), const Offset(7, 32), const Offset(-2, 32), Offset(-4, mid)]);
          _facet(canvas, palette.face, [const Offset(1, 0), const Offset(6, 0), Offset(11, mid), const Offset(5, 32), const Offset(0, 32), Offset(-2, mid)]);
          _facet(canvas, palette.bed, [const Offset(6, 1), const Offset(14, 5), Offset(11, mid), Offset(3, mid + 4)]);
          _facet(canvas, palette.edge, [const Offset(1, 1), const Offset(4, 7), Offset(0, mid), Offset(-2, mid)]);
          _facet(canvas, tones.dark60, [Offset(3, mid), const Offset(7, 32), const Offset(2, 30)]);
          canvas.restore();
        }
        // A lip where open ground above meets a wall going down.
        if (y > 0 && _open(Cell(x, y - 1)) && _wall(Cell(x, y + 1))) {
          final double n = (k % 11).toDouble();
          canvas
            ..save()
            ..translate(x * 32.0, y * 32.0);
          _crag(canvas, palette, 0, -2, 32, 10 + n, k % 11, cold);
          _facet(canvas, tones.dark50, [Offset(0, 6 + n), Offset(12, 10 + n), Offset(32, 6 + n), Offset(32, 16 + n), Offset(0, 14 + n)]);
          canvas.restore();
        }
      }
    }
    canvas.restore();
  }

  /// Paints gravel over every cell where [floor] is true, with darker
  /// margins along walls and wet margins along [water]. With [veins], a
  /// few cells get glinting crystals of [RockPalette.gem]. [region], in
  /// cells, limits the work, so a large map can be painted over several
  /// frames with the same result.
  void paintFloor(Canvas canvas, RockPalette palette, {required bool Function(Cell cell) floor, bool Function(Cell cell)? water, bool veins = false, Rectangle<int>? region}) {
    final int soil = palette.soil.toARGB32();
    final int dark = palette.dark.toARGB32();
    final int edge = palette.edge.toARGB32();
    final int gem = palette.gem.toARGB32();
    final List<Float64List> variants = _gravel(palette);
    final RectBatch batch = _batch;
    final double sx = tileSize.width / 32;
    final double sy = tileSize.height / 32;
    void rect(double x, double y, double w, double h, int argb) => batch.add(x * sx, y * sy, w * sx, h * sy, argb);
    final Rectangle<int> cells = cellBounds(width, height, region);
    final int x0 = cells.left;
    final int y0 = cells.top;
    final int x1 = cells.left + cells.width;
    final int y1 = cells.top + cells.height;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final Cell p = Cell(x, y);
        if (!floor(p)) {
          continue;
        }
        final double l = x * 32.0;
        final double t = y * 32.0;
        final int v = cellHash(x, y, seed) % 13;
        rect(l, t, 32, 32, soil);
        final Float64List marks = variants[v];
        for (var i = 0; i < marks.length; i += 5) {
          rect(l + marks[i], t + marks[i + 1], marks[i + 2], marks[i + 3], marks[i + 4].toInt());
        }
        if (veins && v == 5) {
          rect(l + 9, t + 12, 3, 5, gem);
          rect(l + 13, t + 15, 2, 3, fadeArgb(gem, .7));
          rect(l + 10, t + 12, 1, 2, 0xffffffff);
        }
        for (final Facing f in Facing.values) {
          final Cell q = p + f.delta;
          final bool wet = water?.call(q) ?? false;
          if (!wet && !_wall(q)) {
            continue;
          }
          final int alpha = wet ? 60 : (f == Facing.up ? 75 : 45);
          final int tone = (wet ? 0xff175169 : dark) & 0xffffff;
          for (var j = 0; j < 3; j++) {
            final double d = j * 3.0;
            final double u = l + (f.x < 0 ? d : (f.x > 0 ? 29 - d : 0));
            final double w = t + (f.y < 0 ? d : (f.y > 0 ? 29 - d : 0));
            rect(u, w, f.x == 0 ? 32 : 3, f.y == 0 ? 32 : 3, (max(0, alpha - j * 19) << 24) | tone);
          }
          if (wet) {
            rect(l + (f.x > 0 ? 30 : 0), t + (f.y > 0 ? 30 : 0), f.x == 0 ? 32 : 2, f.y == 0 ? 32 : 2, fadeArgb(edge, .56));
          }
        }
      }
    }
    batch.draw(canvas);
  }

  final _batch = RectBatch(1024);
  final _variants = Expando<List<Float64List>>();

  // The 13 gravel patterns of a palette, as (x, y, width, height, colour).
  List<Float64List> _gravel(RockPalette palette) => _variants[palette] ??= [
    for (var v = 0; v < 13; v++) _pattern(palette, v),
  ];

  Float64List _pattern(RockPalette palette, int v) {
    final rand = Random(v * 241 + 17 + seed);
    final marks = <double>[];
    void mark(num x, num y, num w, num h, int argb) => marks.addAll([x.toDouble(), y.toDouble(), w.toDouble(), h.toDouble(), argb.toDouble()]);
    final int bed = palette.bed.toARGB32() & 0xffffff;
    for (var i = 0; i < 32; i++) {
      final int dx = rand.nextInt(29);
      final int dy = rand.nextInt(31);
      final int tone = i.isEven ? bed : 0xfff0cc;
      final int w = 1 + rand.nextInt(min(6, 32 - dx));
      final int h = 1 + rand.nextInt(2);
      mark(dx, dy, w, h, ((17 + rand.nextInt(31)) << 24) | tone);
    }
    if (v % 3 == 1) {
      for (var i = 0; i < 3; i++) {
        final int u = 4 + rand.nextInt(21);
        final int w = 4 + rand.nextInt(21);
        final int size = 3 + rand.nextInt(4);
        mark(u - 1, w + 1, size + 2, 2, fadeArgb(palette.dark.toARGB32(), .39));
        mark(u, w, size, 2, palette.face.toARGB32());
        mark(u + 1, w - 1, size - 1, 2, palette.edge.toARGB32());
      }
    }
    return Float64List.fromList(marks);
  }

  final _path = Path();

  void _facet(Canvas canvas, Color color, List<Offset> points) {
    _path
      ..reset()
      ..addPolygon(points, true);
    canvas.drawPath(_path, _pen..color = color);
  }

  // One block of strata: a face, its bedding plane, a lit top and a crack.
  void _crag(Canvas canvas, RockPalette s, double x, double y, double d, double height, int k, bool frost) {
    final double a = x + d;
    final double b = y + height;
    final double crest = x + max(2, d * (4 + k % 8) / 16);
    final double cut = y + height * (3 + k % 5) / 12;
    final double toe = b - 2 - k % 3;
    final double plane = crest + (k % 7 - 3);
    final _Tones tones = _Tones.of(s);
    final Color top = tones.tops[k % 33];
    _facet(canvas, s.dark, [Offset(x, y + 5), Offset(crest, y), Offset(a, y + 4), Offset(a, b), Offset(x, b)]);
    _facet(canvas, s.face, [Offset(x, y + 6), Offset(crest, y), Offset(a, y + 4), Offset(a - 2, toe), Offset(plane, b - 1), Offset(x + 1, toe)]);
    _facet(canvas, tones.bed74, [Offset(crest, y + 2), Offset(a, y + 5), Offset(a - 2, toe), Offset(plane, b - 2), Offset(crest + 2, cut)]);
    _facet(canvas, top, [Offset(x, y + 6), Offset(crest, y), Offset(a, y + 4), Offset(plane, cut), Offset(x + 2, cut + 3)]);
    _facet(canvas, frost ? tones.edge94 : tones.edge60, [Offset(x, y + 5), Offset(crest, y), Offset(a, y + 4), Offset(crest, y + (frost ? 6 : 2))]);
    _facet(canvas, tones.dark44, [Offset(x + 2, cut + 4), Offset(plane, cut), Offset(x + 4, cut + 6), Offset(x + 1, toe)]);
  }
}

// The translucent tones of a palette, computed once.
class _Tones {
  _Tones._(RockPalette p)
    : dark44 = p.dark.withValues(alpha: .44),
      dark50 = p.dark.withValues(alpha: .5),
      dark60 = p.dark.withValues(alpha: .6),
      bed74 = p.bed.withValues(alpha: .74),
      edge60 = p.edge.withValues(alpha: .6),
      edge94 = p.edge.withValues(alpha: .94),
      tops = [for (var i = 0; i < 33; i++) Color.lerp(p.face, p.edge, (28 + i) / 100)!];

  static final _cache = Expando<_Tones>();

  factory _Tones.of(RockPalette palette) => _cache[palette] ??= _Tones._(palette);

  final Color dark44;
  final Color dark50;
  final Color dark60;
  final Color bed74;
  final Color edge60;
  final Color edge94;
  final List<Color> tops;
}
