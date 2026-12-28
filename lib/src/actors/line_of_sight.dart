import 'dart:math';

import 'package:libremon/src/field/facing.dart';

/// How many cells separate a watcher at [from], looking towards [facing],
/// from [target], or null when the target is out of sight. The view
/// stops at the first cell that cannot be entered, after [range] cells.
/// By default the target may occupy a blocked cell. Set [checkTarget] when
/// terrain and level changes also have to allow the last step.
int? sightDistance({
  required Cell from,
  required Facing facing,
  required int range,
  required Cell target,
  required bool Function(Cell from, Cell to) canEnter,
  bool checkTarget = false,
}) {
  var p = from;
  for (var i = 1; i <= range; i++) {
    final Point<int> next = p + facing.delta;
    if (next == target) {
      return !checkTarget || canEnter(p, next) ? i : null;
    }
    if (!canEnter(p, next)) {
      return null;
    }
    p = next;
  }
  return null;
}

/// The cells a watcher crosses to stand next to a target [distance] cells
/// away, ready to talk.
List<Cell> approachPath(Cell from, Facing facing, int distance) => [
  for (var i = 1; i < distance; i++) from + Cell(facing.x * i, facing.y * i),
];
