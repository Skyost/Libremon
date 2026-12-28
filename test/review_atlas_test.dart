import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/tools.dart';

void main() {
  const sizes = {'lake': (8, 8), 'port': (9, 7), 'shop': (6, 4)};
  const Seam<String> seam = (from: 'lake', side: Facing.right, low: 2, high: 4, to: 'port', shift: -1);

  ReviewAtlas<String> layout({
    Map<String, Cell> anchors = const {'port': Cell(8, 3)},
    List<Seam<String>> seams = const [seam],
  }) => ReviewAtlas(MapLinks(sizes, seams), anchors: anchors, id: (name) => name);

  test('an anchor works in reverse without adding the shop to the world', () {
    final ReviewAtlas<String> atlas = layout();
    expect(atlas.origins, {'lake': const Cell(0, 2), 'port': const Cell(8, 3)});
    expect(atlas.geometry('shop'), {'id': 'shop', 'w': 6, 'h': 4});
    expect(atlas.seams.single, ['lake', 'right', 2, 4, 'port', -1]);
    expect(atlas.shots().length, 5);
  });

  test('both cameras target the same point of an odd-width opening', () {
    final List<AtlasShot<String>> shots = layout().shots(selected: {'port'}).toList();
    expect(shots.map((s) => s.key), ['port', 'edge-0-lake', 'edge-0-port']);
    expect(shots.first.center, isNull);
    expect(shots[1].center, const Point<double>(8, 3.5));
    expect(shots[2].center, const Point<double>(0, 2.5));
    expect(layout().shots(selected: {'shop'}).single.map, 'shop');
  });

  test('positive shifts place the destination to the left when travelling north', () {
    final ReviewAtlas<String> atlas = layout(
      anchors: const {'lake': Cell(0, 0)},
      seams: const [(from: 'lake', side: Facing.up, low: 0, high: 3, to: 'port', shift: 2)],
    );
    expect(atlas.origins['port'], const Cell(-2, -7));
    expect(atlas.shots().last.center, const Point<double>(4, 7));
  });

  test('rejects invalid offsets and unanchored groups before capturing', () {
    expect(() => layout(anchors: {}), throwsArgumentError);
    expect(() => layout(anchors: const {'lake': Cell(0, 0), 'port': Cell(8, 0)}), throwsArgumentError);
    expect(() => layout(seams: const [(from: 'lake', side: Facing.down, low: 0, high: 3, to: 'port', shift: -1)]), throwsArgumentError);
    expect(() => ReviewAtlas(MapLinks<String>(sizes, []), anchors: const <String, Cell>{}, id: (_) => 'same'), throwsArgumentError);
  });
}
