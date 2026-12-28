import 'dart:math';

import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/grid.dart';

/// Minimum corner and extent in cells. Rendering and blocking derive their
/// contact point and occupied cells from the very same box.
class CellBox {
  /// A [width] × [height] block of cells from [origin].
  const CellBox(this.origin, this.width, this.height) : assert(width > 0 && height > 0, 'A box covers at least one cell');

  /// The top-left cell.
  final Cell origin;

  /// Width in cells.
  final int width;

  /// Height in cells.
  final int height;

  /// Whether [p] lies in the block.
  bool contains(Cell p) => p.x >= origin.x && p.x < origin.x + width && p.y >= origin.y && p.y < origin.y + height;

  /// Every cell of the block, row by row.
  Iterable<Cell> get cells sync* {
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        yield origin + Cell(x, y);
      }
    }
  }

  /// The ground contact, at the middle of the bottom edge, in pixels.
  Point<double> foot({int tileSize = defaultTileSize, double? inset, TileMetrics? metrics}) =>
      metrics?.foot(origin, columns: width, rows: height, inset: inset) ?? Point((origin.x + width / 2) * tileSize, (origin.y + height) * tileSize - (inset ?? 3.0));
}

/// How an object in front of a character lets it show through.
enum Cover {
  /// Hides the character completely.
  opaque,

  /// A bulky object, such as a bush: the head stays visible.
  face,

  /// A thin post: hides the legs, keeps the head and shoulders.
  pole,

  /// A lamp post with a wide head: a softer falloff along the torso.
  lantern,

  /// A roof edge or an awning: the top of the character shows through.
  roof,
}

/// A point light carried by an object, [height] pixels above its contact.
typedef Emitter = ({double height, double radius});

/// The geometry of an upright object, in map pixels relative to its ground
/// contact. Only the base, [baseWidth] × [baseDepth], blocks movement.
class FieldShape {
  /// The shape of an object type, in pixels.
  const FieldShape(
    this.name,
    this.width,
    this.height, {
    this.cover = Cover.opaque,
    this.opaqueBase = 0,
    this.baseWidth = 0,
    this.baseDepth = 0,
    this.shadow = 0,
    this.light,
    this.upright = false,
    this.sortOffset = 0,
  });

  /// The name of the object type.
  final String name;

  /// Drawn width, in pixels.
  final double width;

  /// Drawn height, in pixels.
  final double height;

  /// Width of the part standing on the ground.
  final double baseWidth;

  /// Depth of the part standing on the ground.
  final double baseDepth;

  /// Radius of the ground shadow.
  final double shadow;

  /// Shifts the draw order, for example to put an awning behind a
  /// character standing on its row.
  final double sortOffset;

  /// Keeps square pixels on a foreshortened ground.
  final bool upright;

  /// The light it gives, if any.
  final Emitter? light;

  /// How characters show through it.
  final Cover cover;

  /// Height of the solid lower part that never lets a character show
  /// through, such as the counter of a stall.
  final double opaqueBase;

  /// Places the shape with its contact at [foot]. [level] is the elevation
  /// of the ground there; [interaction] the cell to face to use it.
  FieldObject at(
    Point<double> foot, {
    int level = 0,
    Cell? interaction,
    int tileSize = defaultTileSize,
    TileMetrics? metrics,
  }) => FieldObject(this, foot, level, interaction, tileSize: tileSize, metrics: metrics);
}

/// An object placed on the map.
class FieldObject {
  /// A [shape] standing at [foot].
  const FieldObject(
    this.shape,
    this.foot,
    this.level,
    this.interaction, {
    int tileSize = defaultTileSize,
    this.metrics,
  }) : _tileSize = tileSize;

  /// Its shape.
  final FieldShape shape;

  /// Where it touches the ground, in cells.
  final Point<double> foot;

  /// The level it stands on.
  final int level;
  final int _tileSize;

  /// Optional rectangular grid, taking precedence over the square tile size.
  final TileMetrics? metrics;

  /// Width of one tile in world pixels.
  int get tileSize => metrics?.width ?? _tileSize;

  /// The cell from which the player interacts with it, if any.
  final Cell? interaction;

  Cell _cellAt(double x, double y) => metrics?.cellAt(x, y) ?? fieldCell(x, y, tileSize: tileSize);

  /// The cell it stands on.
  Cell get cell => _cellAt(foot.x, foot.y - .001);

  /// Its depth, to sort it among characters.
  double get depth => foot.y + shape.sortOffset;

  /// The ground it covers, in cells.
  Rectangle<double> get footprint => Rectangle(
    foot.x - shape.baseWidth / 2,
    foot.y - shape.baseDepth,
    shape.baseWidth,
    shape.baseDepth,
  );

  /// The cells covered by the base, never by the upright silhouette.
  Iterable<Cell> get occupied sync* {
    if (shape.baseWidth <= 0 || shape.baseDepth <= 0) {
      return;
    }
    final Rectangle<double> r = footprint;
    final Cell a = _cellAt(r.left, r.top);
    final Cell b = _cellAt(r.right - .001, r.bottom - .001);
    for (int y = a.y; y <= b.y; y++) {
      for (int x = a.x; x <= b.x; x++) {
        yield Cell(x, y);
      }
    }
  }

  /// Where the carried light shines, in map pixels.
  Point<double>? get lightPoint {
    final Emitter? light = shape.light;
    return light == null ? null : Point(foot.x, foot.y - light.height);
  }
}
