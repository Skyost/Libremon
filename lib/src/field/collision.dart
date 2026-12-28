import 'dart:math';

import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/field_map.dart';

/// Movement rules on a [FieldMap]. The same predicates apply at every
/// traversed cell. Occupants are checked separately from fixed obstacles,
/// so a player can push a boulder that a wandering character cannot.
class FieldCollision {
  /// Collision on [map], with [solid] objects and [occupied] cells.
  const FieldCollision(this.map, {this.solid, this.occupied});

  /// The terrain.
  final FieldMap map;

  /// Fixed obstacles placed on walkable terrain, such as signs or furniture.
  final bool Function(Cell)? solid;

  /// Moving occupants, such as characters or boulders.
  final bool Function(Cell)? occupied;

  /// Whether [p] is outside the map or holds a solid object.
  bool blocked(Cell p) => !map.contains(p) || (solid?.call(p) ?? false);

  /// Whether [p] is blocked or taken by a character.
  bool occupiedAt(Cell p) => blocked(p) || (occupied?.call(p) ?? false);

  /// Whether one can step from [from] to [to], swimming when [water] is true.
  bool canEnter(Cell from, Cell to, {bool water = false}) =>
      from.squaredDistanceTo(to) == 1 && map.grid.allows(from, to) && (water ? map.at(to) == Surface.water : map.walkable(to)) && !occupiedAt(to);

  /// Whether a character can stand on [p].
  bool standable(Cell p) => (map.walkable(p) || map.at(p) == Surface.water) && !occupiedAt(p);

  /// Whether [p] on this map and [q] on [neighbor] form a seamless border.
  bool connects(Cell p, FieldCollision neighbor, Cell q) => standable(p) && neighbor.standable(q) && map.grid.level(p) == neighbor.map.grid.level(q);

  /// Where a step from [p] towards [dir] ends, including slides on ice.
  /// Returns null when the step is not possible.
  Cell? destination(Cell p, Facing dir, {bool water = false}) {
    final Point<int> q = p + dir.delta;
    if (!canEnter(p, q, water: water) || map.at(q) == Surface.pit) {
      return null;
    }
    return map.at(q) == Surface.ice ? slide(q, dir, (_) => false) : q;
  }

  /// A boulder moves one cell. A sliding block moves to the last free ice
  /// cell. Every intermediate contact must be free at the same time.
  Cell? pushTarget(Cell p, Facing face, {required bool ice}) {
    bool free(Cell q) => canEnter(q - face.delta, q) && (!ice || map.at(q) == Surface.ice);
    Point<int> dest = p + face.delta;
    if (!free(dest)) {
      return null;
    }
    while (ice && free(dest + face.delta)) {
      dest += face.delta;
    }
    return dest;
  }

  /// Checks a straight jump from [from] to [to]. Covered passages of the
  /// grid are on a lower plane and do not block the jump.
  bool clearTransit(Cell from, Cell to) {
    final Point<int> delta = to - from;
    if (delta.x != 0 && delta.y != 0 || from == to || !map.contains(from) || !map.contains(to)) {
      return false;
    }
    final Point<int> step = Cell(delta.x.sign, delta.y.sign);
    for (Point<int> p = from + step; p != to; p += step) {
      if (!map.grid.passages.contains(p) && occupiedAt(p)) {
        return false;
      }
    }
    return !occupiedAt(to);
  }

  /// Stops at the last free contact before the animation starts, so the
  /// result never depends on the frame rate. [push] may move an occupant
  /// out of the way and return true.
  Cell slide(Cell start, Facing direction, bool Function(Cell) push) {
    var p = start;
    while (map.at(p) == Surface.ice) {
      final Point<int> next = p + direction.delta;
      if (!map.walkable(next) || !map.grid.allows(p, next) || blocked(next)) {
        break;
      }
      if ((occupied?.call(next) ?? false) && !push(next)) {
        break;
      }
      p = next;
    }
    return p;
  }

  /// The closest cell reachable from [from] that satisfies [goal], for
  /// example to move a restored player out of a new obstacle. The search
  /// only crosses cells accepted by [through], by default walkable ground
  /// and water. [from] itself is always expanded.
  Cell? nearest(
    Cell from,
    bool Function(Cell) goal, {
    bool Function(Cell)? through,
    int limit = 4096,
  }) {
    final bool Function(Cell) crosses = through ?? (p) => map.walkable(p) || map.at(p) == Surface.water;
    final queue = [from];
    final seen = {from};
    for (var i = 0; i < queue.length && i < limit; i++) {
      final Cell p = queue[i];
      if (goal(p)) {
        return p;
      }
      if (i > 0 && !crosses(p)) {
        continue;
      }
      for (final Facing side in Facing.values) {
        final Point<int> next = p + side.delta;
        if (seen.add(next) && map.contains(next) && map.grid.allows(p, next)) {
          queue.add(next);
        }
      }
    }
    return null;
  }

  /// Where a restored character should stand: [saved] if it can still
  /// stand there, otherwise the closest free cell, searching through any
  /// cell of the map, since a new obstacle may now cover [saved]. [avoid]
  /// excludes cells such as doors, so a resume never triggers a warp.
  Cell resumeCell(Cell saved, {bool Function(Cell)? avoid}) {
    bool fits(Cell p) => map.walkable(p) && !occupiedAt(p) && !(avoid?.call(p) ?? false);
    if (fits(saved)) {
      return saved;
    }
    return nearest(saved, fits, through: (_) => true, limit: map.width * map.height) ?? saved;
  }
}
