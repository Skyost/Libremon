import 'package:libremon/src/field/facing.dart';

/// The 8-neighbour mask used to pick a border tile ("blob" autotiling).
///
/// Bits 0 to 3 follow [Facing]: down, up, left, right. Bits 4 to 7 are the
/// corners up-left, up-right, down-left, down-right. A corner counts only
/// if both adjacent sides also connect, which leaves 47 distinct masks.
/// [joins] may look into a neighbouring map.
int terrainMask(Cell p, bool Function(Cell) joins) {
  if (!joins(p)) {
    return 0;
  }
  var mask = 0;
  for (final Facing side in Facing.values) {
    if (joins(p + side.delta)) {
      mask |= 1 << side.index;
    }
  }
  for (var i = 0; i < 4; i++) {
    final Facing x = i.isEven ? Facing.left : Facing.right;
    final Facing y = i < 2 ? Facing.up : Facing.down;
    final int pair = (1 << x.index) | (1 << y.index);
    if (mask & pair == pair && joins(p + x.delta + y.delta)) {
      mask |= 16 << i;
    }
  }
  return mask;
}
