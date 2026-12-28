import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/placement.dart';

/// Trace every bend in forced movement. Repeating a cell with the same
/// direction ends a loop, even when the map has no explicit stop tile.
List<Cell> conveyorPath(Cell start, {required Facing? Function(Cell, Facing?) heading, required bool Function(Cell, Cell) canEnter}) {
  final route = <Cell>[];
  final seen = <(Cell, Facing)>{};
  Cell pos = start;
  Facing? direction;
  while (true) {
    direction = heading(pos, direction);
    if (direction == null || !seen.add((pos, direction))) {
      break;
    }
    if (route.isEmpty) {
      route.add(start);
    }
    final Cell next = pos + direction.delta;
    if (!canEnter(pos, next)) {
      break;
    }
    route.add(next);
    pos = next;
  }
  return route;
}

/// A bank of switches, each of which reverses a group of doors.
class SwitchBoard<K extends Object> {
  /// Bind the board to saved flags, leaving unrelated flags untouched.
  const SwitchBoard(this.flags, this.groups, {this.closedInitially = const {}, this.overrideOpen});

  /// Persistent set of active switches.
  final Set<K> flags;

  /// Affected doors per switch.
  final Map<K, Iterable<int>> groups;

  /// Closed doors in the initial configuration.
  final Set<int> closedInitially;

  /// Optional permanent override.
  final K? overrideOpen;

  /// Resolve overlapping groups by parity.
  bool closed(int door) {
    if (overrideOpen != null && flags.contains(overrideOpen)) {
      return false;
    }
    bool result = closedInitially.contains(door);
    for (final K key in groups.keys) {
      if (flags.contains(key) && groups[key]!.contains(door)) {
        result = !result;
      }
    }
    return result;
  }

  /// Toggle one known switch and return its new state.
  bool toggle(K key) {
    if (!groups.containsKey(key)) {
      throw ArgumentError.value(key);
    }
    if (flags.remove(key)) {
      return false;
    }
    flags.add(key);
    return true;
  }

  /// Restore switches and doors to their initial states.
  void reset() {
    flags.removeAll(groups.keys);
    if (overrideOpen != null) {
      flags.remove(overrideOpen);
    }
  }
}

/// Check the entire swept footprint before committing a multi-cell push.
CellBox? moveBlock(CellBox box, Facing direction, {int steps = 1, required bool Function(Cell) free}) {
  if (steps < 0) {
    throw RangeError.value(steps);
  }
  CellBox current = box;
  for (var i = 0; i < steps; i++) {
    final next = CellBox(current.origin + direction.delta, box.width, box.height);
    if (next.cells.any((p) => !box.contains(p) && !free(p))) {
      return null;
    }
    current = next;
  }
  return current;
}

/// Editable zone backed by the game's persistent placement map.
class HabitatLayout<T extends Object> {
  /// The game supplies each element's footprint and the bounds of the site.
  const HabitatLayout(this.blocks, {required this.limit, required this.size});

  /// Anchor to placed element.
  final Map<Cell, T> blocks;

  /// Maximum number of elements.
  final int limit;

  /// Width and height in cells.
  final (int, int) Function(T) size;

  /// Shared geometry for collision and selection.
  CellBox footprint(Cell anchor, T item) {
    final (int w, int h) = size(item);
    return CellBox(anchor, w, h);
  }

  /// Locate a placement even when the selected cell is away from its anchor.
  Cell? originAt(Cell at) {
    for (final MapEntry<Cell, T> entry in blocks.entries) {
      if (footprint(entry.key, entry.value).contains(at)) {
        return entry.key;
      }
    }
    return null;
  }

  /// Revalidate the whole area after any intervening confirmation dialog.
  bool fits(Cell at, T item, bool Function(Cell) allowed) => blocks.length < limit && footprint(at, item).cells.every((p) => allowed(p) && originAt(p) == null);

  /// Commit only when all cells are free.
  bool place(Cell at, T item, bool Function(Cell) allowed) {
    if (!fits(at, item, allowed)) {
      return false;
    }
    blocks[at] = item;
    return true;
  }

  /// Compute encounter modifiers per category at the current habitat age.
  List<int> influence({required int age, required int categories, required int? Function(T) category, required int Function(int age, int category) value}) {
    final List<int> points = List.filled(categories, 0);
    for (final T block in blocks.values) {
      final int? kind = category(block);
      if (kind != null) {
        points[kind] += value(age, kind);
      }
    }
    return points;
  }

  /// Earliest day on which a requested mix fits in this zone.
  ({int days, List<int> counts})? plan(List<int> needs, {required int age, required int last, required int step, required int Function(int, int) value}) {
    if (step <= 0) {
      throw RangeError.value(step);
    }
    for (int day = age; day <= last; day += step - day % step) {
      final List<int> counts = [for (var i = 0; i < needs.length; i++) (needs[i] / value(day, i)).ceil()];
      if (counts.fold<int>(0, (a, b) => a + b) <= limit) {
        return (days: day - age, counts: counts);
      }
    }
    return null;
  }
}
