import 'dart:math';

/// A stable pseudo-random value from 0 to 65535 for cell ([x], [y]).
///
/// Procedural detail drawn from it is the same whatever the order or the
/// region painted, so a map baked in several slices matches one baked in a
/// single pass. Vary [seed] between maps and [salt] between uses in a cell.
int cellHash(int x, int y, [int seed = 0, int salt = 0]) {
  int h = (x * 73856093) ^ (y * 19349663) ^ ((seed * 31 + salt) * 83492791);
  h = (h ^ (h >>> 13)) * 0x5bd1e995;
  return (h ^ (h >>> 15)) & 0xffff;
}

/// The cells of a [width] × [height] map inside [region], or all of them
/// when [region] is null.
Rectangle<int> cellBounds(int width, int height, [Rectangle<int>? region]) {
  final whole = Rectangle<int>(0, 0, width, height);
  return region == null ? whole : (whole.intersection(region) ?? const Rectangle<int>(0, 0, 0, 0));
}

/// Square regions of [size] cells covering a [width] × [height] map, row
/// by row, to bake a map over several frames.
Iterable<Rectangle<int>> cellRegions(int width, int height, {int size = 8}) sync* {
  if (size < 1) {
    throw RangeError.value(size, 'size');
  }
  for (var y = 0; y < height; y += size) {
    for (var x = 0; x < width; x += size) {
      yield Rectangle(x, y, min(size, width - x), min(size, height - y));
    }
  }
}
