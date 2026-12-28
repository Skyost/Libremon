import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/core.dart';

void main() {
  test('A placement rejects the entire footprint if any cell conflicts', () {
    const Cell door = Cell(1, 2);
    final FootprintGrid<String> grid = FootprintGrid<String>((p) => p != door);
    expect(grid.reserve('lamp', const [Cell(2, 1)]), isTrue);
    expect(grid.reserve('house', const CellBox(Cell(0, 0), 3, 2).cells), isFalse);
    expect(grid.reserve('tree', const [Cell(0, 0), door]), isFalse);
    expect(grid.cells, [const Cell(2, 1)]);
    final CellBox? fit = grid.fitFront(const CellBox(Cell(0, 0), 3, 2), 1);
    expect(fit?.width, 2);
    expect(fit?.height, 2);
    expect(grid.reserve('house', fit!.cells), isTrue);
    expect(grid[door], isNull);
    expect(grid.fitFront(const CellBox(Cell(0, 0), 3, 2), 1), isNull);
  });

  test('Half-tile samples keep their sign north and west of the origin', () {
    for (int x = -17; x <= 17; x++) {
      for (int y = -17; y <= 17; y++) {
        final Cell p = Cell(x, y);
        for (final Cell offset in const [Cell(0, 0), Cell(1, 0), Cell(0, 1), Cell(1, 1)]) {
          expect(GroundLattice.cellAt(x * 2 + offset.x, y * 2 + offset.y), p);
        }
      }
    }
  });

  test('Independent lattice windows agree at negative and positive seams', () {
    GroundSample sample(Cell p) => p.x < 0 ? (height: 0.0, rgb: 0xff0000) : (height: 2.0, rgb: 0x0000ff);
    final GroundLattice a = GroundLattice(sample);
    final GroundLattice b = GroundLattice((p) => sample(p + const Cell(8, -3)));
    expect(a.at(-1, -1), sample(const Cell(-1, -1)));
    expect(a.at(0, 0), (height: 1.0, rgb: 0x800080));
    for (var y = -8; y < 8; y++) {
      expect(a.at(0, y), b.at(-16, y + 6));
    }
  });

  test('Every contour uses each changing edge once and keeps diagonal islands apart', () {
    const List<Cell> cells = [Cell(-1, -1), Cell(0, -1), Cell(0, 0), Cell(-1, 0)];
    for (var mask = 0; mask < 16; mask++) {
      final Set<Cell> inside = {
        for (var i = 0; i < 4; i++)
          if ((mask & (1 << i)) != 0) cells[i],
      };
      final List<ContourEdge> edges = contourAt(const Cell(0, 0), inside.contains).toList();
      final List<Cell> ends = [
        for (final (a, b) in edges) ...[a, b],
      ];
      expect(ends.toSet().length, ends.length);
      expect(
        ends.length,
        [
          for (var i = 0; i < 4; i++)
            if (inside.contains(cells[i]) != inside.contains(cells[(i + 1) % 4])) i,
        ].length,
      );
      if (mask == 5) {
        expect(edges, const [(Cell(-1, 0), Cell(0, -1)), (Cell(1, 0), Cell(0, 1))]);
      }
    }
  });
}
