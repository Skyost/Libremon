import 'dart:math';

import 'package:libremon/src/field/facing.dart';

/// An edge of a rectangular map.
Cell mapEdge(int width, int height, Facing side, int lane) => switch (side) {
  Facing.left => Cell(0, lane),
  Facing.right => Cell(width - 1, lane),
  Facing.up => Cell(lane, 0),
  Facing.down => Cell(lane, height - 1),
};

/// A seamless border between two maps. Lanes [low] to [high] of the
/// [side] of [from] continue on the opposite side of [to], shifted by
/// [shift] lanes.
typedef Seam<K> = ({K from, Facing side, int low, int high, K to, int shift});

/// A neighbouring map seen across one side of the current map.
class VistaPlacement<K extends Object> {
  /// A placed map with zero or more openings, in tile coordinates.
  VistaPlacement(this.map, this.side, this.origin, this.size, Iterable<(int, int)> openings) : _openings = List.of(openings);

  /// Wrap an existing placement without reindexing its openings.
  VistaPlacement.from(VistaPlacement<K> other) : this(other.map, other.side, other.origin, other.size, other._openings);

  /// The neighbouring map.
  final K map;

  /// The side of the current map it lies beyond.
  final Facing side;

  /// Its origin, in cells of the current map.
  final Cell origin;

  /// Its size, in cells.
  final (int, int) size;

  final List<(int, int)> _openings;

  /// The lanes of [side] that open onto the neighbour, as `(low, high)`.
  late final List<(int, int)> openings = List.unmodifiable(_openings);

  /// Whether the cell [p] of the current grid belongs to the neighbour.
  bool contains(Cell p) => p.x >= origin.x && p.x < origin.x + size.$1 && p.y >= origin.y && p.y < origin.y + size.$2;

  /// How strongly the camera may look across, from 0 to 1, for a position
  /// at [lane] (in cells, along the side). It fades over [reach] cells
  /// away from the openings, so solid borders stay clamped.
  double cameraWeight(double lane, {double reach = 5}) {
    var distance = reach;
    for (final (lo, hi) in _openings) {
      distance = min(distance, max(0.0, max(lo - lane, lane - hi - 1)));
    }
    final double k = (1 - distance / reach).clamp(0.0, 1.0);
    return k * k * (3 - 2 * k);
  }
}

/// The size of each map, and the seams that join them.
class MapLinks<K extends Object> {
  /// Maps of [sizes] joined by [seams].
  MapLinks(this.sizes, Iterable<Seam<K>> seams) : seams = List.unmodifiable(seams);

  /// The size of each map, in cells.
  final Map<K, (int, int)> sizes;

  /// The seams, each declared once.
  final List<Seam<K>> seams;

  /// Seams seen from [here], including those declared from the other map.
  Iterable<Seam<K>> boundaries(K here) sync* {
    for (final Seam<K> s in seams) {
      if (s.from == here) {
        yield s;
      }
      if (s.to == here) {
        yield (
          from: here,
          side: s.side.opposite,
          low: s.low + s.shift,
          high: s.high + s.shift,
          to: s.from,
          shift: -s.shift,
        );
      }
    }
  }

  bool _contains(K map, Cell p) {
    final (int w, int h) = sizes[map]!;
    return p.x >= 0 && p.y >= 0 && p.x < w && p.y < h;
  }

  /// Visible neighbours, grouped by destination and offset, in seam order.
  /// This also works in Dart-only map compilers.
  List<VistaPlacement<K>> placements(K here) {
    final byPlace = <(K, Cell), VistaPlacement<K>>{};
    for (final Seam<K> seam in boundaries(here)) {
      final (int, int)? size = sizes[seam.to];
      if (size == null) {
        continue;
      }
      final Cell origin = neighborOrigin(here, seam);
      final VistaPlacement<K>? existing = byPlace[(seam.to, origin)];
      if (existing == null) {
        byPlace[(seam.to, origin)] = VistaPlacement(seam.to, seam.side, origin, size, [(seam.low, seam.high)]);
      } else {
        existing._openings.add((seam.low, seam.high));
      }
    }
    return List.unmodifiable(byPlace.values);
  }

  /// Every neighbour of [here] with its bounds in the cells of [here],
  /// whether or not it is drawn across the edge, to preload them all.
  List<(K, Rectangle<int>)> neighbourBounds(K here) => [
    for (final VistaPlacement<K> p in placements(here)) (p.map, Rectangle(p.origin.x, p.origin.y, p.size.$1, p.size.$2)),
  ];

  /// The map and cell reached by stepping off [here] from [from] towards
  /// [dir], or null when the step stays inside or leads nowhere.
  (K, Cell)? crossing(K here, Cell from, Facing dir) {
    if (!_contains(here, from) || _contains(here, from + dir.delta)) {
      return null;
    }
    final int lane = dir.x == 0 ? from.x : from.y;
    for (final Seam<K> s in boundaries(here)) {
      if (s.side != dir || lane < s.low || lane > s.high || !sizes.containsKey(s.to)) {
        continue;
      }
      final (int w, int h) = sizes[s.to]!;
      final Cell at = mapEdge(w, h, s.side.opposite, lane + s.shift);
      if (_contains(s.to, at)) {
        return (s.to, at);
      }
    }
    return null;
  }

  /// Origin of the adjoining map, in the local grid of [here]. The same
  /// offset serves painting, queries and traversal.
  Cell neighborOrigin(K here, Seam<K> seam) {
    final (int w, int h) = sizes[here]!;
    final (int nw, int nh) = sizes[seam.to]!;
    return mapEdge(w, h, seam.side, 0) + seam.side.delta - mapEdge(nw, nh, seam.side.opposite, seam.shift);
  }

  /// Pairs of facing cells along [seam], to check that both sides line up.
  Iterable<(Cell, Cell)> borderPairs(K here, Seam<K> seam) sync* {
    final (int w, int h) = sizes[here]!;
    final Cell offset = neighborOrigin(here, seam);
    final length = seam.side.x == 0 ? w : h;
    for (var lane = 0; lane < length; lane++) {
      final Cell p = mapEdge(w, h, seam.side, lane);
      final Point<int> q = p + seam.side.delta - offset;
      if (_contains(seam.to, q)) {
        yield (p, q);
      }
    }
  }
}

/// Where to place an actor arriving through a door or warp at [exit]:
/// one step away from the map edge or wall the exit sits against, when
/// that cell is [free], facing away from the exit.
(Cell, Facing) defaultArrival(
  Cell exit,
  int width,
  int height,
  bool Function(Cell) free, {
  Facing? facing,
}) {
  final Facing face =
      facing ??
      (exit.y == 0
          ? Facing.down
          : exit.y == height - 1
          ? Facing.up
          : exit.x == 0
          ? Facing.right
          : exit.x == width - 1
          ? Facing.left
          : Facing.down);
  final Point<int> step = exit + face.delta;
  return (free(step) ? step : exit, face);
}
