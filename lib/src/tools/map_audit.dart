import 'dart:math';

import 'package:libremon/src/field/collision.dart';
import 'package:libremon/src/field/connections.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/field_map.dart';

/// A shortest route in player actions, including each environment state.
class MapSolution<S extends Object, A extends Object> {
  MapSolution._(List<S> states, List<A> actions) : states = List.unmodifiable(states), actions = List.unmodifiable(actions);

  /// Initial state followed by the result of each action.
  final List<S> states;

  /// Ordered inputs to replay.
  final List<A> actions;

  /// Confirm every intermediate result after a map or rule change.
  bool verify(S? Function(S, A) move) {
    for (int i = 0; i < actions.length; i++) {
      if (move(states[i], actions[i]) != states[i + 1]) {
        return false;
      }
    }
    return true;
  }
}

/// A door, stairs or warp at [cell], leading to [exit] on map [to].
typedef Portal<K> = ({Cell cell, K to, Cell exit});

/// A problem found by [MapAudit].
class MapIssue<K> {
  /// A problem at [cell] of [map].
  const MapIssue(this.map, this.cell, this.code, this.message, {this.error = false});

  /// The map.
  final K map;

  /// The cell.
  final Cell cell;

  /// A stable identifier: `duplicate`, `destination`, `arrival`,
  /// `dead-end`, `seam`, `level`, `cut`, `coordinates`, `overlap`,
  /// `unreachable` or `inaccessible`.
  final String code;

  /// A description for the designer.
  final String message;

  /// Errors break the game. Other issues deserve a look.
  final bool error;

  @override
  String toString() => '${error ? 'ERROR' : 'check'} $map (${cell.x}, ${cell.y}) $code: $message';
}

/// A static review of a set of maps. It assumes every traversal ability,
/// such as crossing water. Scripted entrances, puzzles and event gates
/// still need a playthrough.
class MapAudit<K extends Object> {
  /// Search immutable states with value equality, including puzzle configuration.
  /// A null result means no solution exists. Hitting a budget is inconclusive.
  static MapSolution<S, A>? solve<S extends Object, A extends Object>(
    Iterable<S> starts, {
    required bool Function(S) goal,
    required Iterable<A> Function(S) actions,
    required S? Function(S, A) move,
    int? limit,
  }) {
    if (limit != null && limit < 1) {
      throw RangeError.value(limit);
    }
    final queue = <S>[];
    final parent = <S, (S, A)?>{};
    void visit(S state, (S, A)? via) {
      if (parent.containsKey(state)) {
        return;
      }
      if (limit != null && queue.length >= limit) {
        throw StateError('Map search budget exhausted');
      }
      parent[state] = via;
      queue.add(state);
    }

    for (final S start in starts) {
      visit(start, null);
    }
    for (int i = 0; i < queue.length; i++) {
      final S state = queue[i];
      if (goal(state)) {
        final path = <S>[state];
        final inputs = <A>[];
        while (parent[path.last] != null) {
          final (S previous, A input) = parent[path.last]!;
          path.add(previous);
          inputs.add(input);
        }
        return MapSolution._(path.reversed.toList(), inputs.reversed.toList());
      }
      for (final A action in actions(state)) {
        final S? next = move(state, action);
        if (next != null) {
          visit(next, (state, action));
        }
      }
    }
    return null;
  }

  /// An audit of [maps].
  MapAudit(
    this.maps, {
    this.links,
    this.portals = const {},
    this.objects = const {},
    this.entries = const {},
    this.landing,
  });

  /// The collision of each map.
  final Map<K, FieldCollision> maps;

  /// The seams between maps, if any.
  final MapLinks<K>? links;

  /// The portals of each map.
  final Map<K, List<Portal<K>>> portals;

  /// Interactive objects by cell, such as signs, items or characters.
  final Map<K, Map<Cell, String>> objects;

  /// Extra starting cells, for arrivals that happen without a portal.
  final Map<K, Iterable<Cell>> entries;

  /// Where an actor lands after taking a portal. Defaults to [defaultArrival].
  final (Cell, Facing) Function(K from, Portal<K> portal)? landing;

  final _issues = <MapIssue<K>>[];
  final _reachable = <K, Set<Cell>>{};

  /// Whether a player can stop on [p] after [run].
  bool canStop(K map, Cell p) => _reachable[map]?.contains(p) ?? false;

  void _report(K map, Cell p, String code, String message, {bool error = false}) => _issues.add(MapIssue(map, p, code, message, error: error));

  (Cell, Facing) _land(K from, Portal<K> portal) {
    final (Cell, Facing) Function(K from, Portal<K> portal)? custom = landing;
    if (custom != null) {
      return custom(from, portal);
    }
    final FieldCollision target = maps[portal.to]!;
    return defaultArrival(portal.exit, target.map.width, target.map.height, target.standable);
  }

  /// Runs every check and returns the problems found.
  List<MapIssue<K>> run() {
    _issues.clear();
    _reachable.clear();
    final arrivals = <K, Set<Cell>>{};
    for (final K k in maps.keys) {
      _portals(k, arrivals);
      _seams(k);
      _objects(k);
    }
    for (final K k in maps.keys) {
      _access(k, arrivals[k]);
    }
    return List.unmodifiable(_issues);
  }

  void _portals(K k, Map<K, Set<Cell>> arrivals) {
    final seen = <Cell>{};
    for (final Portal<K> portal in portals[k] ?? <Portal<K>>[]) {
      final Cell p = portal.cell;
      if (!seen.add(p)) {
        _report(k, p, 'duplicate', 'Two portals on the same cell', error: true);
      }
      final FieldCollision? target = maps[portal.to];
      if (target == null || !target.map.contains(portal.exit)) {
        _report(k, p, 'destination', '${portal.to} ${portal.exit} does not exist', error: true);
        continue;
      }
      final (Cell arrival, _) = _land(k, portal);
      (arrivals[portal.to] ??= {}).add(arrival);
      if (!target.standable(arrival)) {
        _report(k, p, 'arrival', '${portal.to} $arrival is blocked', error: true);
      } else if (!Facing.values.any((f) => target.canEnter(arrival, arrival + f.delta)) && !(portals[portal.to] ?? []).any((back) => back.cell == arrival)) {
        _report(portal.to, arrival, 'dead-end', 'No way out after arriving from $k');
      }
    }
  }

  void _seams(K k) {
    final MapLinks<K>? links = this.links;
    if (links == null) {
      return;
    }
    final FieldCollision here = maps[k]!;
    for (final Seam<K> seam in links.boundaries(k)) {
      final FieldCollision? next = maps[seam.to];
      final int length = seam.side.x == 0 ? here.map.width : here.map.height;
      final Cell start = mapEdge(
        here.map.width,
        here.map.height,
        seam.side,
        seam.low.clamp(0, length - 1),
      );
      if (next == null || seam.low > seam.high || seam.low < 0 || seam.high >= length) {
        _report(k, start, 'seam', 'Invalid border towards ${seam.to}', error: true);
        continue;
      }
      var open = false;
      for (final (p, q) in links.borderPairs(k, seam)) {
        final int lane = seam.side.x == 0 ? p.x : p.y;
        if (lane < seam.low || lane > seam.high) {
          continue;
        }
        final bool a = here.standable(p);
        final bool b = next.standable(q);
        if (a != b) {
          _report(k, p, 'seam', 'Check the way back from ${seam.to} $q', error: true);
        } else if (a && here.map.grid.level(p) != next.map.grid.level(q)) {
          _report(k, p, 'level', 'Height differs from ${seam.to} $q', error: true);
        }
        open |= a && b;
      }
      if (!open) {
        _report(k, start, 'cut', 'No passage towards ${seam.to}', error: true);
      }
    }
  }

  void _objects(K k) {
    final FieldMap map = maps[k]!.map;
    final used = <Cell, String>{};
    void mark(Cell p, String name) {
      if (!map.contains(p)) {
        _report(k, p, 'coordinates', '$name is outside the map', error: true);
      } else if (used[p] case final other?) {
        _report(k, p, 'overlap', '$other and $name');
      } else {
        used[p] = name;
      }
    }

    for (final Portal<K> portal in portals[k] ?? <Portal<K>>[]) {
      mark(portal.cell, 'portal to ${portal.to}');
    }
    (objects[k] ?? const {}).forEach(mark);
  }

  /// Reachable stops, including terminal cells such as doors. A starting
  /// point is always expanded, even when it doubles as an exit.
  static Set<Cell> reachable(Iterable<Cell> starts, void Function(Cell, void Function(Cell?, {bool terminal})) expand) {
    final Set<Cell> seen = starts.toSet();
    final List<Cell> queue = seen.toList();
    void visit(Cell? next, {bool terminal = false}) {
      if (next != null && seen.add(next) && !terminal) {
        queue.add(next);
      }
    }

    for (var i = 0; i < queue.length; i++) {
      expand(queue[i], visit);
    }
    return seen;
  }

  void _access(K k, Set<Cell>? arrivals) {
    final FieldCollision c = maps[k]!;
    final starts = <Cell>{...?entries[k], ...?arrivals};
    for (final Seam<K> seam in links?.boundaries(k) ?? <Seam<K>>[]) {
      for (final (p, _) in links!.borderPairs(k, seam)) {
        if (c.standable(p)) {
          starts.add(p);
        }
      }
    }
    final Set<Cell> reached = _reachable[k] = reachable(starts.where(c.standable), (p, visit) {
      for (final Facing f in Facing.values) {
        for (final water in const [false, true]) {
          visit(c.destination(p, f, water: water));
        }
      }
    });
    if (reached.isEmpty) {
      return;
    }
    for (final Portal<K> portal in portals[k] ?? <Portal<K>>[]) {
      if (!reached.contains(portal.cell) && !Facing.values.any((f) => reached.contains(portal.cell + f.delta))) {
        _report(k, portal.cell, 'unreachable', 'Portal to ${portal.to}');
      }
    }
    (objects[k] ?? const {}).forEach((p, name) {
      if (!reached.contains(p) && !Facing.values.any((f) => reached.contains(p + f.delta))) {
        _report(k, p, 'inaccessible', name);
      }
    });
  }
}

/// Every cell of [map] for which [test] holds, row by row.
Iterable<Cell> cellsWhere(FieldMap map, bool Function(Cell) test) sync* {
  for (var y = 0; y < map.height; y++) {
    for (var x = 0; x < map.width; x++) {
      final Point<int> p = Cell(x, y);
      if (test(p)) {
        yield p;
      }
    }
  }
}
