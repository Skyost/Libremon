import 'package:libremon/src/field/autotiling.dart';
import 'package:libremon/src/field/connections.dart';
import 'package:libremon/src/field/facing.dart';

/// Read-only queries across the seams of a map, in its local coordinates.
///
/// Rendering needs the terrain just beyond the edges, to draw the
/// neighbouring maps and to autotile the border, even where the seam is
/// closed to movement. These queries never trigger anything, so they are
/// safe to call while a frame is drawn.
class MapNeighborhood<K extends Object, T> {
  /// The terrain around [here] and across its seams in [links].
  MapNeighborhood(this.here, this.links, {required this.terrain, this.outside}) : _placements = null;

  /// Use an existing visual layout, including diagonal maps and closed edges.
  /// Only the home map has dimensions in [links] here. No travel links are
  /// inferred from visual placements.
  MapNeighborhood.placed(this.here, (int, int) size, Iterable<VistaPlacement<K>> placements, {required this.terrain, this.outside})
    : _placements = placements,
      links = MapLinks({here: size}, const []);

  final Iterable<VistaPlacement<K>>? _placements;

  /// The current map.
  final K here;

  /// The seams between maps.
  final MapLinks<K> links;

  /// The terrain of a cell of a map, or null outside that map.
  final T? Function(K map, Cell p) terrain;

  /// The terrain beyond every map, for example the void or deep water.
  final T? outside;

  late final List<VistaPlacement<K>> _views = _placements?.toList(growable: false) ?? links.placements(here);

  /// The map and local cell shown at [p], or null beyond every map.
  (K, Cell)? locate(Cell p) {
    final (int w, int h) = links.sizes[here]!;
    if (p.x >= 0 && p.y >= 0 && p.x < w && p.y < h) {
      return (here, p);
    }
    for (final VistaPlacement<K> view in _views) {
      if (view.contains(p)) {
        return (view.map, p - view.origin);
      }
    }
    return null;
  }

  /// The terrain at [p], on this map or a neighbour, or the outside.
  T? at(Cell p) {
    final (K, Cell)? target = locate(p);
    return target == null ? outside : terrain(target.$1, target.$2);
  }

  /// The [terrainMask] of [p], looking across the seams.
  int mask(Cell p, bool Function(T? terrain) joins) => terrainMask(p, (q) => joins(at(q)));
}
