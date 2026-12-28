import 'dart:math';

/// A cell on a tile grid.
typedef Cell = Point<int>;

/// The four directions of grid movement. [opposite] relies on the order.
enum Facing {
  /// Towards the bottom of the screen.
  down(0, 1),

  /// Towards the top of the screen.
  up(0, -1),

  /// Towards the left.
  left(-1, 0),

  /// Towards the right.
  right(1, 0);

  const Facing(this.x, this.y);

  /// The horizontal step, -1, 0 or 1.
  final int x;

  /// The vertical step, -1, 0 or 1.
  final int y;

  /// The step as a cell offset.
  Cell get delta => Cell(x, y);

  /// The opposite direction.
  Facing get opposite => values[index ^ 1];
}
