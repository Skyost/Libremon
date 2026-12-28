import 'dart:convert';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/widgets.dart' show SizedBox;
import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  testWidgets('A restored persistent location is visible on the first frame', (tester) async {
    const child = SizedBox(width: 50, height: 25);
    await tester.pumpWidget(const LocationBanner(place: 'home', from: Offset.zero, hold: null, child: child));
    expect(find.byWidget(child), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('A scene change drops callbacks from the old cast', () {
    final path = GridPathfinder(FieldCollision(FieldMap(2, 1, [Surface.floor, Surface.floor])));
    var current = true;
    final stage = StoryStage<String>(path, isCurrent: () => current);
    late Continue resume;
    stage.play([(next) => resume = next], then: () => fail('Resumed a discarded scene'));
    expect(stage.playing, isTrue);
    current = false;
    resume();
    expect(stage.playing, isFalse);
  });

  testWidgets('A reviewer can stop after one sheet without rendering later maps', (tester) async {
    await tester.runAsync(() async {
      const sheet = ContactSheet(columns: 2, rows: 1, cell: Size(40, 20));
      final rendered = <String>[];
      final SheetPage first = await sheet.pages(['a', 'b', 'c'], (name) async {
        rendered.add(name);
        return (caption: name, image: await renderToImage(const Size(12, 12), (_, _) {}), columns: <Object?>[]);
      }).first;
      expect(rendered, ['a', 'b']);
      expect(first.rows.last, [1, 2, 'b']);
    });
  });

  test('A tray keeps its locked pieces and rejects drops on occupied slots', () {
    final board = TilePuzzle.restore(
      2,
      [4, 3, 0, 2],
      [0, 3, 0, 0],
      locked: {0},
      empty: 0,
      targets: {0: 4, 2: 3},
    );
    board
      ..select(0)
      ..rotate(0)
      ..rotate(2)
      ..select(2);
    expect(board.held, isNull);
    expect(board.moves, 0);
    final copy = TilePuzzle.fromJson(jsonDecode(jsonEncode(board)) as Map<Object?, Object?>);
    copy
      ..select(1)
      ..select(0)
      ..select(3);
    expect(copy.held, 1);
    expect(copy.moves, 0);
    copy.select(2);
    expect(copy.pieces, [4, 0, 3, 2]);
    expect(copy.turns, [0, 0, 3, 0]);
    expect(copy.solved, isFalse);
    copy.rotate(2);
    expect(copy.solved, isTrue);
    expect(copy.moves, 2);
    expect(board.solved, isFalse);
  });

  test('Line of sight may require entering the target terrain', () {
    int? see(bool check) => sightDistance(
      from: const Cell(0, 0),
      target: const Cell(2, 0),
      facing: Facing.right,
      range: 2,
      canEnter: (_, to) => to.x < 2,
      checkTarget: check,
    );
    expect(see(false), 2);
    expect(see(true), isNull);
  });

  test('A diagonal placement is visible without inventing a travel link', () {
    final around = MapNeighborhood<String, String>.placed(
      'home',
      (4, 4),
      [VistaPlacement('corner', Facing.up, const Cell(-3, -2), (3, 2), const [])],
      terrain: (map, _) => map,
      outside: 'void',
    );
    expect(around.locate(const Cell(-1, -1)), ('corner', const Cell(2, 1)));
    expect(around.at(const Cell(-1, 0)), 'void');
    expect(around.at(const Cell(0, 0)), 'home');
    expect(around.links.boundaries('home'), isEmpty);
  });

  test('Camera margins can differ across the scene and collapse in a small room', () {
    const bounds = Rectangle<double>(0, 0, 100, 40);
    expect(CameraRig.constrain(const Point(0, 20), bounds, const Point(40, 35)), const Point(40.0, 20.0));
    expect(CameraRig.constrain(const Point(93, 1), bounds, const Point(40, 30), trailing: const Point(20, 10)), const Point(80.0, 20.0));
  });

  test('An asymmetric pair layout leaves single battles unchanged', () {
    const formation = BattleFormation(near: Offset(.25, .75), nearPair: (Offset(-.1, 0), Offset(.2, -.1)));
    const size = Size(400, 200);
    expect(formation.foot(size, player: true), const Offset(100, 150));
    expect(formation.foot(size, player: true, count: 2), const Offset(60, 150));
    expect(formation.foot(size, player: true, slot: 1, count: 2), const Offset(180, 130));
  });
}
