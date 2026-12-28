import 'dart:math';

import 'package:libremon/src/field/connections.dart';
import 'package:libremon/src/field/facing.dart';

/// One plate for the offline viewer. A null center requests the entire map.
/// Otherwise the center is a continuous position in the map's own cell space.
/// Write each lighting pass to `<key>-<hour>.png`.
typedef AtlasShot<K> = ({K map, String key, Point<double>? center});

/// Places continuous maps and plans both views of each boundary for review.
///
/// Supply one [anchors] entry per connected group. Leave separate interiors
/// unanchored to browse them through doors and search. [id] provides the stable
/// names used in the catalogue, image filenames and saved annotations.
class ReviewAtlas<K extends Object> {
  /// Build a layout using exactly the offsets used by [MapLinks].
  ReviewAtlas(this.links, {required Map<K, Cell> anchors, required this.id}) {
    final names = <String>{};
    for (final MapEntry<K, (int, int)> entry in links.sizes.entries) {
      final (int w, int h) = entry.value;
      final String name = id(entry.key);
      if (w <= 0 || h <= 0 || !RegExp(r'^[a-zA-Z0-9_][a-zA-Z0-9_-]*$').hasMatch(name) || !names.add(name)) {
        throw ArgumentError('Invalid size or duplicate/invalid atlas identifier $name');
      }
    }
    for (final Seam<K> seam in links.seams) {
      int length(K map) {
        final (int, int)? size = links.sizes[map];
        if (size == null) {
          throw ArgumentError('Unknown atlas map $map');
        }
        return seam.side.x == 0 ? size.$1 : size.$2;
      }

      if (seam.low < 0 || seam.high < seam.low || seam.high >= length(seam.from) || seam.low + seam.shift < 0 || seam.high + seam.shift >= length(seam.to)) {
        throw ArgumentError('Opening outside map bounds $seam');
      }
    }
    final positions = <K, Cell>{};
    final List<MapEntry<K, Cell>> todo = anchors.entries.toList();
    while (todo.isNotEmpty) {
      final MapEntry<K, Cell> entry = todo.removeLast();
      final K map = entry.key;
      final Cell origin = entry.value;
      if (!links.sizes.containsKey(map)) {
        throw ArgumentError('Unknown atlas anchor $map');
      }
      if (positions.containsKey(map)) {
        if (positions[map] != origin) {
          throw ArgumentError('Inconsistent atlas offsets for $map');
        }
        continue;
      }
      positions[map] = origin;
      for (final VistaPlacement<K> placement in links.placements(map)) {
        todo.add(MapEntry(placement.map, origin + placement.origin));
      }
    }
    for (final Seam<K> seam in links.seams) {
      if (!positions.containsKey(seam.from)) {
        throw ArgumentError('No atlas anchor for the group containing ${seam.from}');
      }
    }
    origins = Map.unmodifiable(positions);
  }

  /// Map dimensions and directed seams in capture order.
  final MapLinks<K> links;

  /// Maps game keys to stable file stems.
  final String Function(K) id;

  /// World origins in cells for the maps visible on the overview.
  late final Map<K, Cell> origins;

  /// Catalogue fields for [map], to combine with its title, cells and doors.
  Map<String, Object> geometry(K map) {
    final (int w, int h) = links.sizes[map]!;
    return {
      'id': id(map),
      'w': w,
      'h': h,
      if (origins[map] case final origin?) ...{'x': origin.x, 'y': origin.y},
    };
  }

  /// Ordered seam records for the browser and the incremental publisher.
  List<List<Object>> get seams => [
    for (final s in links.seams) [id(s.from), s.side.name, s.low, s.high, id(s.to), s.shift],
  ];

  /// One full-map plate per selection, then two shots per touching seam.
  /// Both cameras target the exact same world point, even for shifted seams.
  Iterable<AtlasShot<K>> shots({Set<K>? selected}) sync* {
    bool include(K map) => selected == null || selected.contains(map);
    for (final K map in links.sizes.keys.where(include)) {
      yield (map: map, key: id(map), center: null);
    }
    for (final (i, s) in links.seams.indexed) {
      if (!include(s.from) && !include(s.to)) {
        continue;
      }
      final (int w, int h) = links.sizes[s.from]!;
      final double mid = (s.low + s.high + 1) / 2;
      final Point<double> center = switch (s.side) {
        Facing.left => Point<double>(0, mid),
        Facing.right => Point<double>(w.toDouble(), mid),
        Facing.up => Point<double>(mid, 0),
        Facing.down => Point<double>(mid, h.toDouble()),
      };
      final Cell offset = links.neighborOrigin(s.from, s);
      yield (map: s.from, key: 'edge-$i-${id(s.from)}', center: center);
      yield (map: s.to, key: 'edge-$i-${id(s.to)}', center: Point<double>(center.x - offset.x, center.y - offset.y));
    }
  }
}
