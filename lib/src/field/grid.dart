import 'dart:math';

/// Default size of a square tile, in pixels.
const defaultTileSize = 32;

/// Pixel dimensions of an orthogonal grid. All points here are in world
/// units, before applying camera zoom or device pixel ratio.
class TileMetrics {
  /// Specify independent world dimensions in pixels.
  TileMetrics(this.width, this.height) {
    if (width <= 0 || height <= 0) {
      throw ArgumentError('Invalid tile dimensions');
    }
  }

  /// Horizontal distance between adjacent columns.
  final int width;

  /// Vertical distance between adjacent rows.
  final int height;

  /// Convert world coordinates to the cell containing the point.
  Point<int> cellAt(num x, num y) => Point((x / width).floor(), (y / height).floor());

  /// Bottom centre of an actor or a multi-cell object. [inset] is an
  /// optional override in world pixels for art with a custom baseline.
  Point<double> foot(Point<int> origin, {int columns = 1, int rows = 1, double? inset}) => Point((origin.x + columns / 2) * width, (origin.y + rows) * height - (inset ?? height * 3 / 32));
}

/// Sparse elevation metadata. A flat map needs no storage per tile.
class FieldGrid {
  /// A grid with [levels], [links] between cells and covered [passages].
  const FieldGrid({this.levels = const {}, this.links = const {}, this.passages = const {}});

  /// A grid on a single level.
  static const flat = FieldGrid();

  /// Elevation of each raised or lowered cell. Missing cells are at level 0.
  final Map<Point<int>, int> levels;

  /// Explicit one-way connections between adjacent cells, such as ramps.
  final Set<(Point<int>, Point<int>)> links;

  /// Covered cells, for example a gallery under a bridge.
  final Set<Point<int>> passages;

  /// Reads `{"levels": [[x, y, z]], "links": [[x, y, u, v]], "passages": [[x, y]]}`.
  factory FieldGrid.parse(Object? raw, int width, int height) {
    if (raw == null) {
      return flat;
    }
    if (raw is! Map) {
      throw const FormatException('The spatial data must be an object');
    }
    for (final Object? key in raw.keys) {
      if (!const {'levels', 'passages', 'links'}.contains(key)) {
        throw FormatException('Unknown spatial property $key');
      }
    }
    Point<int> cell(Object? x, Object? y) {
      if (x is! int || y is! int || x < 0 || y < 0 || x >= width || y >= height) {
        throw FormatException('Coordinates outside the map ($x, $y)');
      }
      return Point(x, y);
    }

    List<Object?> rows(String key) {
      final Object? rows = raw[key] ?? const <Object?>[];
      if (rows is! List) {
        throw FormatException('A list is expected for $key');
      }
      return rows;
    }

    final passages = <Point<int>>{};
    for (final Object? row in rows('passages')) {
      if (row case [final x, final y]) {
        if (passages.add(cell(x, y))) {
          continue;
        }
      }
      throw FormatException('Invalid passage $row');
    }
    final levels = <Point<int>, int>{};
    final links = <(Point<int>, Point<int>)>{};
    for (final Object? row in rows('levels')) {
      if (row case [final x, final y, final int z]) {
        final Point<int> p = cell(x, y);
        if (levels.containsKey(p)) {
          throw FormatException('Duplicate level $p');
        }
        levels[p] = z;
      } else {
        throw FormatException('Invalid level $row');
      }
    }
    for (final Object? row in rows('links')) {
      if (row case [final x, final y, final u, final v]) {
        final Point<int> p = cell(x, y);
        final Point<int> q = cell(u, v);
        if (p.squaredDistanceTo(q) != 1 || !links.add((p, q))) {
          throw FormatException('Invalid link $row');
        }
      } else {
        throw FormatException('Invalid link $row');
      }
    }
    return FieldGrid(
      levels: Map.unmodifiable(levels),
      links: Set.unmodifiable(links),
      passages: Set.unmodifiable(passages),
    );
  }

  /// The level of [cell], 0 when not listed.
  int level(Point<int> cell) => levels[cell] ?? 0;

  // A declared edge overrides connectivity in BOTH directions.
  // An ordinary slope needs two entries, a drop needs only one.
  /// Whether one can step between [a] and [b], given their levels and links.
  bool allows(Point<int> a, Point<int> b) => (links.isEmpty && levels.isEmpty) || links.contains((a, b)) || (!links.contains((b, a)) && level(a) == level(b));
}

/// The cell containing a point given in pixels.
Point<int> fieldCell(num x, num y, {int tileSize = defaultTileSize}) => Point((x / tileSize).floor(), (y / tileSize).floor());

/// Where an actor standing on [p] touches the ground, in pixels.
Point<double> groundPoint(Point<int> p, {double inset = 3, int tileSize = defaultTileSize}) => Point(p.x * tileSize + tileSize / 2, (p.y + 1) * tileSize - inset);
