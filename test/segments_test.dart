import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/core.dart';

void main() {
  test('Every four-way mask preserves its direction and its opposite', () {
    const Cell p = Cell(4, 4);
    for (var mask = 0; mask < 16; mask++) {
      final Set<Cell> cells = {
        const Cell(3, 3),
        for (final Facing side in Facing.values)
          if (mask & (1 << side.index) != 0) p + side.delta,
      };
      final CellLinks links = CellLinks.at(p, cells.contains);
      expect(links.bits, mask);
      expect(links.degree, cells.length - 1);
      expect(links.corner, const {5, 6, 9, 10}.contains(mask));
      for (final Facing side in Facing.values) {
        expect(links.ends(side).start, links.ends(side.opposite).end);
        expect(links.ends(side).end, !cells.contains(p + side.delta));
      }
    }
  });

  test('Rows and columns stop before gaps and include both map margins', () {
    const Cell gap = Cell(1, 1);
    expect(cellRuns(3, 2, (p) => p != gap), const [
      (first: Cell(0, 0), length: 3),
      (first: Cell(0, 1), length: 1),
      (first: Cell(2, 1), length: 1),
    ]);
    expect(cellRuns(2, 3, (p) => p != gap, vertical: true), const [
      (first: Cell(0, 0), length: 3),
      (first: Cell(1, 0), length: 1),
      (first: Cell(1, 2), length: 1),
    ]);
    expect(cellRuns(0, 3, (_) => true), isEmpty);
  });

  test('A short face keeps its footing and never overlaps the rear lip', () {
    const ReliefSection section = ReliefSection(extent: 32, rear: 7, inset: 5, rise: 24);
    expect((section.crest, section.foot, section.height), (7, 27, 20));
    const ReliefSection flat = ReliefSection(extent: 8, rise: 0);
    expect((flat.crest, flat.height), (8, 0));
  });
}
