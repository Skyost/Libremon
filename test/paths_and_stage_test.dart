import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/core.dart';

GridPathfinder grid(List<String> rows, {bool water = false, FieldGrid heights = FieldGrid.flat}) => GridPathfinder(
  FieldCollision(
    FieldMap.parse(rows, {
      '.': Surface.floor,
      '#': Surface.wall,
      '_': Surface.ice,
      'o': Surface.pit,
      '~': Surface.water,
    }, grid: heights),
  ),
  water: water,
);

void main() {
  const Cell origin = Cell(0, 0);
  const Cell east = Cell(1, 0);
  const Cell far = Cell(2, 0);
  const Cell south = Cell(0, 1);
  const Cell middle = Cell(1, 1);
  test('Impossible endpoints fail before expansion, temporary reservations can expire', () {
    var checks = 0;
    final finder = GridPathfinder(
      FieldCollision(
        FieldMap(3, 2, List.filled(6, Surface.floor)),
        solid: (cell) {
          checks++;
          return cell == far;
        },
        occupied: (cell) => cell == south,
      ),
    );
    expect(finder.path(origin, far), isNull);
    expect(checks, lessThanOrEqualTo(2));
    expect(finder.path(origin, origin, avoid: {origin}), [origin]);
    expect(finder.path(origin, south), isNull);
    final traffic = CellReservations()..reserve([origin, east, far]);
    checks = 0;
    expect(finder.path(middle, far, reservations: traffic), isNull);
    expect(checks, 1);
    expect(finder.path(middle, east, reservations: traffic), [middle, middle, east]);
    expect(() => finder.path(middle, far, reservations: traffic, maxSteps: -1), throwsRangeError);
  });

  test('Shortest walk, avoid list, water, pits, and a directed ramp', () {
    final GridPathfinder walk = grid(['.o.', '...', '##~']);
    expect(walk.path(origin, far), [origin, south, middle, const Cell(2, 1), far]);
    expect(walk.path(origin, far, avoid: {middle}), isNull);
    expect(walk.path(origin, far, maxSteps: 3), isNull);
    expect(walk.path(origin, origin), [origin]);
    expect(walk.path(origin, const Cell(2, 2)), isNull);
    expect(grid(['~~~'], water: true).path(origin, far), [origin, east, far]);
    final GridPathfinder ramp = grid(['..'], heights: FieldGrid(levels: {east: 1}, links: {(origin, east)}));
    expect(ramp.path(origin, east), [origin, east]);
    expect(ramp.path(east, origin), isNull);
  });

  test('Invalid starts fail even when the actor would never move', () {
    final GridPathfinder finder = grid(['#..']);
    expect(finder.path(origin, origin), isNull);
    expect(finder.plan<String>({'guard': origin}, {}), isNull);
  });

  test('A reserved wait is reproduced one cell behind', () {
    final lead = StageWalk.timed([origin, east, east, far], Facing.right);
    final StageWalk tail = lead.behind(const Cell(-1, 0));
    expect(tail.cells, [const Cell(-1, 0), origin, east, east]);
    expect(tail.duration, lead.duration);
    expect(tail.at(2.5 * lead.pace).moving, isFalse);
  });

  test('A blocked route after a prompt releases the stage and camera', () {
    final camera = CameraRig(viewport: const Point(8, 8));
    final stage = StoryStage<String>(grid(['.#.']), camera: camera)..enter('hero', origin, Facing.right);
    late Continue answer;
    stage.play([
      (next) => answer = next,
      Sequence.parallel([
        stage.pan(const Point(5, 6)),
        stage.move({'hero': far}),
      ]),
    ]);
    expect(() => answer(), throwsStateError);
    expect(stage.playing, isFalse);
    expect(camera.panning, isFalse);
    expect(stage.positions['hero'], origin);
    stage.play([
      stage.turn('hero', [Facing.left]),
    ]);
    stage.tick(.2);
    expect(stage.pose('hero').facing, Facing.left);
  });

  test('Slides traverse each cell and cannot stop or turn halfway', () {
    final GridPathfinder paths = grid(['.__.']);
    expect(paths.path(origin, east), isNull);
    expect(paths.path(origin, const Cell(3, 0)), [origin, east, far, const Cell(3, 0)]);
    expect(paths.path(origin, const Cell(3, 0), avoid: {far}), isNull);
    expect(grid(['.__#']).path(origin, far), [origin, east, far]);
  });

  test('No swap, no shared endpoint and no partial reservation', () {
    final r = CellReservations();
    expect(r.reserve([origin, east, far]), isTrue);
    expect(r.reserve([east, origin]), isFalse);
    expect(r.reserve([south, middle, east, far]), isFalse);
    expect(r.reserve([south, middle, east]), isTrue);
    expect(r.free(east, 99), isFalse);
    expect(r.reserve([const Cell(0, 5), origin]), isFalse);
    expect(r.free(const Cell(0, 5), 0), isTrue);
  });

  test('Two crossing actors wait, stationary bystanders keep their cell', () {
    final GridPathfinder finder = grid(['#.#', '...', '#.#']);
    final Map<String, List<Cell>> routes = finder.plan(
      {'h': south, 'v': east},
      {'h': const Cell(2, 1), 'v': const Cell(1, 2)},
    )!;
    expect(routes['h'], [south, middle, const Cell(2, 1)]);
    expect(routes['v'], [east, east, middle, const Cell(1, 2)]);
    expect(finder.plan({'h': south, 'v': middle}, {'h': const Cell(2, 1)}), isNull);
    expect(grid(['..']).plan({'a': origin, 'b': east}, {'a': east, 'b': origin}), isNull);
    expect(grid(['...']).plan({'a': origin, 'b': east}, {'a': east, 'b': far})!['a'], [
      origin,
      east,
    ]);
  });

  test('Small groups never cross a wall, swap or share any tick', () {
    final GridPathfinder field = grid(['...', '.#.', '...']);
    final List<Cell> cells = [
      for (var y = 0; y < 3; y++)
        for (var x = 0; x < 3; x++)
          if (x != 1 || y != 1) Cell(x, y),
    ];
    final random = Random(81);
    for (var n = 0; n < 150; n++) {
      cells.shuffle(random);
      final Map<int, Cell> starts = {for (int i = 0; i < 3; i++) i: cells[i]};
      cells.shuffle(random);
      final Map<int, Cell> goals = {for (int i = 0; i < 3; i++) i: cells[i]};
      final Map<int, List<Cell>>? paths = field.plan(starts, goals);
      if (paths == null) {
        continue;
      }
      for (final int id in starts.keys) {
        final List<Cell> path = paths[id]!;
        expect(path.first, starts[id]);
        expect(path.last, goals[id]);
        expect(path, isNot(contains(middle)));
      }
      Cell at(int i, int t) => paths[i]![min(t, paths[i]!.length - 1)];
      for (var tick = 1; tick < paths.values.map((p) => p.length).reduce(max); tick++) {
        final List<Cell> before = [for (final int i in starts.keys) at(i, tick - 1)];
        final List<Cell> after = [for (final int i in starts.keys) at(i, tick)];
        expect(after.toSet(), hasLength(3));
        for (final int i in starts.keys) {
          expect(before[i].squaredDistanceTo(after[i]), lessThanOrEqualTo(1));
          for (final int j in starts.keys.where((j) => j != i)) {
            expect(after[i] == before[j] && after[j] == before[i], isFalse);
          }
        }
      }
    }
  });

  test('A reserved wait holds the neutral pose and ends on the right face', () {
    final stage = StoryStage<String>(grid(['#.#', '...', '#.#']))
      ..enter('h', south, Facing.right)
      ..enter('v', east, Facing.down);
    stage.play([
      stage.move({'h': const Cell(2, 1), 'v': const Cell(1, 2)}, pace: 1),
    ]);
    stage.tick(.5);
    expect(stage.pose('v').moving, isFalse);
    expect(stage.pose('h').moving, isTrue);
    stage.tick(2.5);
    expect(stage.playing, isFalse);
    expect(stage.pose('v').facing, Facing.down);
    expect(stage.positions['v'], const Cell(1, 2));
  });

  test('A parallel pan, approach, player prompt and turn consume time once', () {
    final rig = CameraRig(viewport: const Point(8, 8));
    final stage = StoryStage<String>(grid(['....', '....']), camera: rig)
      ..enter('npc', origin, Facing.left)
      ..enter('hero', const Cell(3, 0), Facing.left);
    late Continue answer;
    int ended = 0;
    stage.play([
      Sequence.parallel([
        stage.approach('npc', 'hero', pace: .25),
        stage.pan(const Point(6, 4), seconds: 1, zoom: 2),
      ]),
      (next) => answer = next,
      stage.turn('npc', [Facing.up, Facing.left], pace: .25),
      stage.pause(.25),
    ], then: () => ended++);
    stage.tick(.5);
    expect(stage.positions['npc'], far);
    expect(stage.pose('npc').facing, Facing.right);
    expect(rig.center, const Point<double>(3, 2));
    stage.tick(1);
    expect(rig.zoom, 2);
    expect(ended, 0);
    answer();
    answer();
    stage.tick(.75);
    expect(ended, 1);
    expect(stage.pose('npc').facing, Facing.left);
  });

  test('A cancelled scene ignores stale callbacks and rolls back an unfinished walk', () {
    final stage = StoryStage<String>(grid(['...']))..enter('actor', origin, Facing.right);
    late Continue stale;
    stage.play([
      (next) => stale = next,
      stage.move({'actor': far}),
    ]);
    stage.play([
      stage.move({'actor': east}, pace: 1),
    ]);
    stale();
    stage.tick(.5);
    expect(stage.pose('actor').progress, .5);
    stage.cancel();
    stage.tick(2);
    expect(stage.positions['actor'], origin);
    expect(stage.pose('actor').moving, isFalse);
    expect(
      () => stage.play([
        stage.move({'actor': const Cell(4, 4)}),
      ]),
      throwsStateError,
    );
    expect(stage.playing, isFalse);
  });

  test('Companion follows through a corner, one tick behind', () {
    final stage = StoryStage<String>(grid(['..#', '#..']))
      ..enter('pet', origin, Facing.right)
      ..enter('hero', east, Facing.right);
    stage.play([stage.escort('hero', 'pet', const Cell(2, 1), pace: .5)]);
    stage.tick(.25);
    expect(stage.pose('pet').to, east);
    expect(stage.pose('hero').to, middle);
    stage.tick(1);
    expect(stage.positions, {'pet': middle, 'hero': const Cell(2, 1)});
    expect(stage.pose('pet').facing, Facing.right);
  });

  test('Camera limits, smoothing, framing, exact endpoints and transient shake', () {
    final camera = CameraRig(
      viewport: const Point(100, 50),
      bounds: const Rectangle(0, 0, 500, 40),
    );
    expect(camera.center, const Point<double>(50, 20));
    camera.follow(() => const Point(400, 20), response: 2);
    camera.tick(.5);
    expect(camera.center.x, closeTo(400 - 350 / exp(1), 1e-8));
    camera.frame(const Rectangle(100, 10, 40, 20), padding: 5, seconds: .5);
    camera.tick(.5);
    expect(camera.zoom, 2);
    expect(camera.center, const Point<double>(120, 20));
    camera.shake(seconds: 1, frequency: 1);
    camera.tick(.25);
    expect(camera.pose.center, isNot(camera.center));
    camera.tick(.75);
    expect(camera.pose.center, camera.center);
    camera.resize(const Point(2000, 120));
    expect(camera.center, const Point<double>(250, 20));
    expect(() => camera.jump(const Point(0, 0), zoom: 0), throwsArgumentError);
  });
}
