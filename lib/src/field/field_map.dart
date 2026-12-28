import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/grid.dart';

/// How a cell can be traversed.
enum Surface {
  /// Walkable ground.
  floor,

  /// Never traversable.
  wall,

  /// Traversable only when [FieldCollision.canEnter] is asked for water.
  water,

  /// Walkable. Movement continues in the same direction until blocked.
  ice,

  /// A hole. Nothing stops on it.
  pit,
}

/// The terrain of a rectangular map, row by row.
class FieldMap {
  /// A [width] × [height] map of [surfaces], row by row.
  FieldMap(this.width, this.height, List<Surface> surfaces, {this.grid = FieldGrid.flat}) : surfaces = List.unmodifiable(surfaces) {
    if (surfaces.length != width * height) {
      throw ArgumentError('Expected ${width * height} cells, got ${surfaces.length}');
    }
  }

  /// Builds a map from text rows. [legend] maps each character to a surface.
  factory FieldMap.parse(
    List<String> rows,
    Map<String, Surface> legend, {
    FieldGrid grid = FieldGrid.flat,
  }) {
    final int width = rows.isEmpty ? 0 : rows.first.length;
    final cells = <Surface>[];
    for (final (y, row) in rows.indexed) {
      if (row.length != width) {
        throw FormatException('Row $y has ${row.length} cells');
      }
      for (final String char in row.split('')) {
        final Surface? surface = legend[char];
        if (surface == null) {
          throw FormatException('Unknown cell "$char" on row $y');
        }
        cells.add(surface);
      }
    }
    return FieldMap(width, rows.length, cells, grid: grid);
  }

  /// Width in cells.
  final int width;

  /// Height in cells.
  final int height;

  /// The surface of each cell, row by row.
  final List<Surface> surfaces;

  /// Levels, ramps and covered passages.
  final FieldGrid grid;

  /// Whether [p] lies on the map.
  bool contains(Cell p) => p.x >= 0 && p.y >= 0 && p.x < width && p.y < height;

  /// Cells outside the map are walls.
  Surface at(Cell p) => contains(p) ? surfaces[p.x + p.y * width] : Surface.wall;

  /// Whether one can walk on [p].
  bool walkable(Cell p) => switch (at(p)) {
    Surface.floor || Surface.ice => true,
    _ => false,
  };
}
