import 'dart:math';

import 'package:collection/collection.dart';
import 'package:libremon/src/field/collision.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/field_map.dart';

/// Paths include their start at tick zero. Each following cell takes one tick,
/// even if an actor waits. The final cell stays occupied until the plan ends.
class CellReservations {
  final _visits = <(Cell, int)>{};
  final _edges = <(Cell, Cell, int)>{};
  final _parked = <Cell, int>{};
  final _last = <Cell, int>{};
  int _horizon = 0;

  /// Whether a cell is unoccupied at the requested tick.
  bool free(Cell cell, int tick) => !_visits.contains((cell, tick)) && (_parked[cell] == null || tick < _parked[cell]!);

  /// Whether an actor may stay here from this tick onward.
  bool canStop(Cell cell, int tick) => !_parked.containsKey(cell) && (_last[cell] ?? -1) < tick;

  /// Excludes both a shared destination and a head-on swap.
  bool canStep(Cell from, Cell to, int tick) => free(to, tick) && !_edges.contains((to, from, tick));

  /// Invalid or conflicting routes change nothing.
  bool reserve(List<Cell> path) {
    if (path.isEmpty || !free(path.first, 0) || !canStop(path.last, path.length - 1)) {
      return false;
    }
    for (var i = 1; i < path.length; i++) {
      if (path[i - 1].squaredDistanceTo(path[i]) > 1 || !canStep(path[i - 1], path[i], i)) {
        return false;
      }
    }
    for (final (i, p) in path.indexed) {
      _visits.add((p, i));
      _last[p] = max(i, _last[p] ?? -1);
      if (i > 0) {
        _edges.add((path[i - 1], p, i));
      }
    }
    _parked[path.last] = path.length - 1;
    _horizon = max(_horizon, path.length - 1);
    return true;
  }
}

typedef _Node = (Cell, int, Facing?);
typedef _Visit = ({_Node node, int tick, int estimate, int order});

/// Shortest four-way walks. Pass a collision grid containing *external*
/// obstacles only when planning a group. Its own actors are reserved here.
class GridPathfinder {
  /// Use a grid containing terrain and obstacles external to the group.
  const GridPathfinder(this.collision, {this.water = false});

  /// Movement rules shared with ordinary field travel.
  final FieldCollision collision;

  /// Restrict travel to water cells when enabled.
  final bool water;

  bool _validStart(Cell p) => !collision.blocked(p) && (water ? collision.map.at(p) == Surface.water : collision.map.walkable(p));

  /// Shortest legal route, including both endpoints, or null if blocked.
  List<Cell>? path(
    Cell from,
    Cell to, {
    Set<Cell> avoid = const {},
    CellReservations? reservations,
    int? maxSteps,
  }) => _search(from, (p) => p == to, avoid, reservations, maxSteps, to);

  /// Returns null if unreachable, and [from] as a single-element list if
  /// already at the goal. After the last moving reservation time is irrelevant.
  List<Cell>? search(
    Cell from,
    bool Function(Cell) goal, {
    Set<Cell> avoid = const {},
    CellReservations? reservations,
    int? maxSteps,
  }) => _search(from, goal, avoid, reservations, maxSteps, null);

  List<Cell>? _search(Cell from, bool Function(Cell) goal, Set<Cell> avoid, CellReservations? reservations, int? maxSteps, Cell? target) {
    if (maxSteps != null && maxSteps < 0) {
      throw RangeError.value(maxSteps);
    }
    if (!_validStart(from) || reservations?.free(from, 0) == false) {
      return null;
    }
    // A parked endpoint can never be held, even if reached before its owner.
    // Temporary visits, on the other hand, can be waited out.
    if (target != null) {
      if (reservations?._parked.containsKey(target) == true) {
        return null;
      }
      if (target != from && (avoid.contains(target) || !_validStart(target) || collision.occupied?.call(target) == true)) {
        return null;
      }
    }
    final _Node start = (from, 0, null);
    // A slide still costs one tick per cell, so Manhattan distance is
    // admissible even with forced moves, obstacles and timed reservations.
    final pending = <_Visit>[];
    final HeapPriorityQueue<_Visit>? heap = target == null
        ? null
        : HeapPriorityQueue<_Visit>((a, b) {
            final int priority = a.estimate.compareTo(b.estimate);
            if (priority != 0) {
              return priority;
            }
            final int depth = b.tick.compareTo(a.tick);
            return depth != 0 ? depth : a.order.compareTo(b.order);
          });
    final back = <_Node, (_Node?, int)>{};
    final int horizon = reservations?._horizon ?? 0;
    var index = 0;
    var order = 0;
    void push(_Node node, _Node? parent, int tick) {
      final (_Node?, int)? previous = back[node];
      if (previous != null && previous.$2 <= tick) {
        return;
      }
      final int distance = target == null ? 0 : (target.x - node.$1.x).abs() + (target.y - node.$1.y).abs();
      if (maxSteps != null && tick + distance > maxSteps) {
        return;
      }
      back[node] = (parent, tick);
      final _Visit item = (node: node, tick: tick, estimate: tick + distance, order: order++);
      if (heap != null) {
        heap.add(item);
      } else {
        pending.add(item);
      }
    }

    push(start, null, 0);
    while (heap?.isNotEmpty ?? (index < pending.length)) {
      final _Visit item = heap?.removeFirst() ?? pending[index++];
      final _Node current = item.node;
      final int tick = item.tick;
      if (back[current]!.$2 != tick) {
        continue;
      }
      final (here, _, forced) = current;
      if (forced == null && goal(here) && (reservations?.canStop(here, tick) ?? true)) {
        final cells = <Cell>[];
        for (_Node? c = current; c != null; c = back[c]!.$1) {
          cells.add(c.$1);
        }
        return cells.reversed.toList(growable: false);
      }
      if (tick == maxSteps) {
        continue;
      }
      void visit(Cell to, Facing? dir) {
        if (avoid.contains(to) || reservations?.canStep(here, to, tick + 1) == false) {
          return;
        }
        // A slide traverses every intermediate cell, including reservations.
        final bool sliding = dir != null && collision.map.at(to) == Surface.ice && collision.canEnter(to, to + dir.delta, water: water);
        final _Node node = (to, min(tick + 1, horizon), sliding ? dir : null);
        push(node, current, tick + 1);
      }

      for (final Facing direction in Facing.values) {
        if (forced != null && forced != direction) {
          continue;
        }
        final Cell next = here + direction.delta;
        if (collision.canEnter(here, next, water: water)) {
          visit(next, direction);
        }
      }
      if (forced == null && tick < horizon) {
        visit(here, null);
      }
    }
    return null;
  }

  /// Plans together with deterministic priorities, retrying each leader.
  /// This is a bounded cooperative search. A blocked group returns null
  /// without moving anyone. Actors omitted from [goals] stay in place.
  Map<A, List<Cell>>? plan<A extends Object>(
    Map<A, Cell> starts,
    Map<A, Cell> goals, {
    Set<Cell> avoid = const {},
    int? maxSteps,
  }) {
    if (!goals.keys.every(starts.containsKey)) {
      throw ArgumentError('Unknown actor');
    }
    if (maxSteps != null && maxSteps < 0) {
      throw RangeError.value(maxSteps);
    }
    if (!starts.values.every(_validStart)) {
      return null;
    }
    final Map<A, Cell> ends = {...starts, ...goals};
    if (starts.values.toSet().length != starts.length || ends.values.toSet().length != starts.length) {
      return null;
    }
    final List<A> moving = goals.keys.where((id) => starts[id] != goals[id]).toList();
    for (var first = 0; first < max(1, moving.length); first++) {
      final reserved = CellReservations();
      final paths = <A, List<Cell>>{};
      for (final A id in starts.keys.where((id) => ends[id] == starts[id])) {
        final List<Cell> route = [starts[id]!];
        if (!reserved.reserve(route)) {
          return null;
        }
        paths[id] = route;
      }
      for (var i = 0; i < moving.length; i++) {
        final A id = moving[(i + first) % moving.length];
        final List<Cell>? route = path(
          starts[id]!,
          ends[id]!,
          avoid: avoid,
          reservations: reserved,
          maxSteps: maxSteps,
        );
        if (route == null || !reserved.reserve(route)) {
          break;
        }
        paths[id] = route;
      }
      if (paths.length == starts.length) {
        return paths;
      }
    }
    return null;
  }
}
