import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  const Map<String, Surface> legend = {
    '.': Surface.floor,
    '#': Surface.wall,
    '~': Surface.water,
    '*': Surface.ice,
    'o': Surface.pit,
  };
  final map = FieldMap.parse(['#######', '#..***.', '#~.*#..', '#..o...'], legend);

  test('Maps parse their rows and treat the outside as walls', () {
    expect((map.width, map.height), (7, 4));
    expect(map.at(const Cell(1, 2)), Surface.water);
    expect(map.at(const Cell(-1, 0)), Surface.wall);
    expect(() => FieldMap.parse(['..', '.'], legend), throwsFormatException);
    expect(() => FieldMap.parse(['.?'], legend), throwsFormatException);
  });

  test('Steps respect terrain, water, obstacles and occupants', () {
    final Set<Point<int>> rock = {const Cell(2, 3)};
    final c = FieldCollision(map, solid: rock.contains, occupied: {const Cell(1, 3)}.contains);
    expect(c.canEnter(const Cell(1, 1), const Cell(2, 1)), isTrue);
    expect(c.canEnter(const Cell(1, 1), const Cell(1, 2)), isFalse);
    expect(c.canEnter(const Cell(1, 1), const Cell(1, 2), water: true), isTrue);
    expect(c.canEnter(const Cell(2, 2), const Cell(2, 3)), isFalse);
    expect(c.canEnter(const Cell(1, 1), const Cell(2, 2)), isFalse, reason: 'diagonal');
    expect(c.standable(const Cell(1, 3)), isFalse);
    expect(c.destination(const Cell(2, 2), Facing.right), const Cell(3, 2), reason: 'wall ahead');
  });

  test('Ice slides to the last free cell and pits stop nothing', () {
    final c = FieldCollision(map);
    expect(c.destination(const Cell(2, 1), Facing.right), const Cell(6, 1));
    expect(c.destination(const Cell(2, 3), Facing.right), isNull);
    var pushed = 0;
    final crowded = FieldCollision(map, occupied: {const Cell(5, 1)}.contains);
    expect(crowded.slide(const Cell(3, 1), Facing.right, (_) => false), const Cell(4, 1));
    expect(crowded.slide(const Cell(3, 1), Facing.right, (_) => ++pushed > 0), const Cell(6, 1));
  });

  test('Boulders, jumps and the nearest free cell', () {
    final c = FieldCollision(map, occupied: {const Cell(4, 2)}.contains);
    expect(c.pushTarget(const Cell(2, 1), Facing.right, ice: false), const Cell(3, 1));
    expect(c.pushTarget(const Cell(2, 1), Facing.right, ice: true), const Cell(5, 1));
    expect(c.pushTarget(const Cell(1, 1), Facing.up, ice: false), isNull);
    expect(c.clearTransit(const Cell(3, 2), const Cell(5, 2)), isFalse);
    expect(c.clearTransit(const Cell(1, 1), const Cell(3, 1)), isTrue);
    expect(c.clearTransit(const Cell(1, 1), const Cell(2, 2)), isFalse);
    expect(c.nearest(const Cell(1, 2), c.standable.call), const Cell(1, 2));
    expect(c.nearest(const Cell(0, 0), (p) => p == const Cell(5, 3)), isNull);
    expect(c.nearest(const Cell(1, 1), (p) => p == const Cell(5, 3)), const Cell(5, 3));
  });
}
