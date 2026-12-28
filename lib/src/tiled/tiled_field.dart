import 'dart:convert';
import 'dart:math';

import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/field_map.dart';
import 'package:libremon/src/field/grid.dart';
import 'package:libremon/src/tools/map_audit.dart';
import 'package:tiled/tiled.dart';

/// Reads a [TiledMap] made with the Tiled editor into Libremon's field.
///
/// Conventions, all optional:
/// - A tile with a `surface` property (`floor`, `wall`, `water`, `ice` or
///   `pit`) gives its surface to the cell. The topmost tile layer that
///   defines one wins. Cells without any are [fallback].
/// - A tile layer named [collisionLayer] overrides the surfaces: any tile
///   there is a wall, unless it has its own `surface` property.
/// - A tile with an integer `level` property raises its cell.
/// - The optional map string property `spatial` carries a JSON [FieldGrid].
///   Explicit levels override tile elevations. Links and passages are in cells.
/// - Objects of class [portalClass] become portals, with the string
///   property `to` (the map) and integer properties `exitX` and `exitY`.
/// - Other objects are listed in [objects] by cell, with their name.
/// - Tile layers with a boolean `above` property are drawn over the
///   characters by [TiledRenderer].
class TiledField {
  /// A field read from [tiled].
  TiledField(
    this.tiled, {
    this.fallback = Surface.floor,
    this.collisionLayer = 'collision',
    this.portalClass = 'portal',
  }) {
    if (tiled.tileWidth <= 0 || tiled.tileHeight <= 0) {
      throw const FormatException('Invalid tile dimensions');
    }
  }

  /// Loads a map from a string, fetching external tilesets and templates
  /// with [loadFile], for example from the asset bundle.
  static Future<TiledField> load(
    String contents,
    Future<String> Function(String path) loadFile, {
    Surface fallback = Surface.floor,
  }) async => TiledField(await TiledMap.fromString(contents, loadFile), fallback: fallback);

  /// The map as read by the tiled package.
  final TiledMap tiled;

  /// The surface of cells without a `surface` property.
  final Surface fallback;

  /// The name of the layer whose tiles block movement.
  final String collisionLayer;

  /// The class of the objects that lead to other maps.
  final String portalClass;

  /// Width in cells.
  int get width => tiled.width;

  /// Height in cells.
  int get height => tiled.height;

  /// Pixel dimensions shared by object placement and terrain drawing.
  late final TileMetrics metrics = TileMetrics(tiled.tileWidth, tiled.tileHeight);

  /// Width for callers working with square cells. Use [metrics] for both axes.
  int get tileSize => metrics.width;

  /// Every visible tile layer, groups flattened, in drawing order.
  late final List<TileLayer> tileLayers = _flatten(tiled.layers).whereType<TileLayer>().toList();

  /// Every object, groups flattened.
  late final List<TiledObject> allObjects = [
    for (final group in _flatten(tiled.layers).whereType<ObjectGroup>()) ...group.objects,
  ];

  static Iterable<Layer> _flatten(List<Layer> layers) sync* {
    for (final layer in layers) {
      if (!layer.visible && layer is! TileLayer) {
        continue;
      }
      if (layer is Group) {
        yield* _flatten(layer.layers);
      } else {
        yield layer;
      }
    }
  }

  final _tiles = <int, Tile?>{};
  Tile? _tile(Gid gid) => gid.tile == 0 ? null : _tiles.putIfAbsent(gid.tile, () => tiled.tileByGid(gid.tile));

  static final Map<String, Surface> _surfaceNames = Surface.values.asNameMap();
  final _terrain = <int, (Surface?, int?)>{};

  (Surface?, int?) _properties(Gid gid) => _terrain.putIfAbsent(gid.tile, () {
    final Tile? tile = _tile(gid);
    return (_surfaceNames[tile?.properties.getValue<String>('surface')], tile?.properties.getValue<int>('level'));
  });

  /// The surfaces, levels and collision of the map.
  late final FieldMap map = () {
    final List<Surface> cells = List.filled(width * height, fallback);
    final levels = <Cell, int>{};
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        Surface? found;
        int? level;
        for (final TileLayer layer in tileLayers.reversed) {
          final Gid? gid = layer.tileData?[y][x];
          if (gid == null || gid.tile == 0) {
            continue;
          }
          final (Surface? surface, int? elevation) = _properties(gid);
          level ??= elevation;
          found ??= surface ?? (layer.name == collisionLayer ? Surface.wall : null);
          if (found != null && level != null) {
            break;
          }
        }
        cells[y * width + x] = found ?? fallback;
        if (level != null && level != 0) {
          levels[Cell(x, y)] = level;
        }
      }
    }
    final String? spatial = tiled.properties.getValue<String>('spatial');
    final FieldGrid authored = spatial == null ? FieldGrid.flat : FieldGrid.parse(jsonDecode(spatial), width, height);
    return FieldMap(
      width,
      height,
      cells,
      grid: FieldGrid(
        levels: {...levels, ...authored.levels},
        links: authored.links,
        passages: authored.passages,
      ),
    );
  }();

  Cell _cellOf(TiledObject o) {
    // Tile objects are anchored at their bottom left corner.
    final double y = o.gid != null ? o.y - .001 : o.y + min(o.height, metrics.height - .001);
    return metrics.cellAt(o.x + min(o.width, metrics.width) / 2, y);
  }

  /// Portals for [MapAudit] and for your warp logic.
  List<Portal<String>> get portals => [
    for (final o in allObjects)
      if (o.type == portalClass)
        (
          cell: _cellOf(o),
          to: o.properties.getValue<String>('to') ?? (throw FormatException('Portal ${o.id} has no "to" property')),
          exit: Cell(
            o.properties.getValue<int>('exitX') ?? 0,
            o.properties.getValue<int>('exitY') ?? 0,
          ),
        ),
  ];

  /// Other objects, by cell, with their name or class.
  Map<Cell, String> get objects => {
    for (final o in allObjects)
      if (o.type != portalClass) _cellOf(o): o.name.isNotEmpty ? o.name : o.type,
  };

  /// Objects of a given class, such as `npc`, `sign` or `spawn`.
  Iterable<TiledObject> objectsOf(String type) => allObjects.where((o) => o.type == type);

  /// The value of the tile property [name] at [p], from the topmost tile
  /// layer that defines it, or null.
  T? propertyAt<T>(Cell p, String name) {
    if (p.x < 0 || p.y < 0 || p.x >= width || p.y >= height) {
      return null;
    }
    for (final TileLayer layer in tileLayers.reversed) {
      final Gid? gid = layer.tileData?[p.y][p.x];
      if (gid == null || gid.tile == 0) {
        continue;
      }
      final T? value = _tile(gid)?.properties.getValue<T>(name);
      if (value != null) {
        return value;
      }
    }
    return null;
  }

  /// Every cell whose tile property [name] equals [value].
  Set<Cell> cellsWith(String name, Object value) => {
    for (var y = 0; y < height; y++)
      for (var x = 0; x < width; x++)
        if (propertyAt<Object>(Cell(x, y), name) == value) Cell(x, y),
  };

  /// The cell of an object.
  Cell cellOf(TiledObject object) => _cellOf(object);
}
