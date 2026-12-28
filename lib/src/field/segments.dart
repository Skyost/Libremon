import 'package:libremon/src/field/facing.dart';

/// Cardinal connections of a cell, in the same bit order as terrainMask.
/// The caller decides which neighbours are compatible and owns the map seams.
extension type const CellLinks(int bits) {
  /// Only tests adjacent cells. A diagonal by itself never makes a connection.
  factory CellLinks.at(Cell p, bool Function(Cell) connects) {
    var mask = 0;
    for (final Facing side in Facing.values) {
      if (connects(p + side.delta)) {
        mask |= 1 << side.index;
      }
    }
    return CellLinks(mask);
  }

  /// Whether this cell connects to [side].
  bool has(Facing side) => bits & (1 << side.index) != 0;

  /// Number of orthogonal branches, including both arms of a through segment.
  int get degree => Facing.values.where(has).length;

  /// Whether the two branches meet at a right angle.
  bool get corner => degree == 2 && has(Facing.left) != has(Facing.right);

  /// Free ends along the supplied axis, in traversal order.
  ({bool start, bool end}) ends(Facing along) => (start: !has(along.opposite), end: !has(along));
}

/// Contiguous spans in a finite grid. A span never crosses a gap, even if
/// the next scan line starts on the same material. [length] is in cells.
Iterable<({Cell first, int length})> cellRuns(
  int width,
  int height,
  bool Function(Cell) accepts, {
  bool vertical = false,
}) sync* {
  final int lines = vertical ? width : height;
  final int extent = vertical ? height : width;
  for (var line = 0; line < lines; line++) {
    Cell point(int i) => vertical ? Cell(line, i) : Cell(i, line);
    int? start;
    for (var i = 0; i <= extent; i++) {
      if (i < extent && accepts(point(i))) {
        start ??= i;
      } else if (start != null) {
        yield (first: point(start), length: i - start);
        start = null;
      }
    }
  }
}

/// A visible face between the upper walkable surface and its foot. All
/// values use the same local units, measured from the back of the cell.
class ReliefSection {
  /// Clip the rise to the space left by a rear lip, and the foot to [extent].
  const ReliefSection({
    required this.extent,
    required this.rise,
    this.rear = 0,
    this.inset = 0,
  }) : assert(
         extent > 0 && rise >= 0 && rear >= 0 && inset >= 0 && rear + inset <= extent,
         'Relief margins must fit inside the cell and heights must be non-negative.',
       );

  /// Depth available to the face.
  final int extent;

  /// Requested visible height.
  final int rise;

  /// Space reserved behind the crest.
  final int rear;

  /// Distance between the foot and the edge of the cell.
  final int inset;

  /// First position below the face, exclusive.
  int get foot => extent - inset;

  /// First position occupied by the face.
  int get crest => (foot - rise).clamp(rear, foot);

  /// Visible height after clipping.
  int get height => foot - crest;
}
