import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  group('Vistas', () {
    // A 10 × 8 town, with a 10 × 20 route above it, joined on lanes 2 to 4.
    final links = MapLinks<String>(
      {'town': (10, 8), 'route': (10, 20)},
      [
        (from: 'town', side: Facing.up, low: 2, high: 4, to: 'route', shift: 0),
      ],
    );
    final MapVistas<String> vistas = MapVistas('town', links);

    test('A neighbour lies beyond its seam and is painted when visible', () {
      final Vista<String> v = vistas.vistas.single;
      expect((v.map, v.side, v.origin), ('route', Facing.up, const Cell(0, -20)));
      expect(v.contains(const Cell(3, -1)), isTrue);
      expect(vistas.visible(const Rect.fromLTWH(0, 0, 320, 256)), isEmpty);
      expect(vistas.visible(const Rect.fromLTWH(0, 0, 320, 256), margin: 1), hasLength(1));
      final offsets = <Offset>[];
      vistas.paint(Canvas(PictureRecorder()), const Rect.fromLTWH(0, -64, 320, 256), (_, map, offset) => offsets.add(offset));
      expect(offsets, [const Offset(0, -640)]);
    });

    test('The compiler and the camera group multiple openings without filling their gap', () {
      final links = MapLinks<int>(
        {0: (32, 20), 1: (32, 20)},
        [
          for (final x in [2, 24]) (from: 0, to: 1, side: Facing.down, low: x, high: x + 1, shift: -2),
        ],
      );
      final VistaPlacement<int> compiled = links.placements(0).single;
      final MapVistas<int> views = MapVistas(0, links, tileSize: const Size(12, 24));
      expect(views.vistas.single.openings, [(2, 3), (24, 25)]);
      expect(views.vistas.single.bounds(views.tileSize).topLeft, const Offset(24, 480));
      expect(compiled.origin, views.vistas.single.origin);
      expect(compiled.cameraWeight(14), 0);
      expect(links.placements(1).single.origin, const Cell(-2, -20));
    });

    test('The camera releases its clamp only near an opening', () {
      final Vista<String> v = vistas.vistas.single;
      expect(v.cameraWeight(3), 1);
      expect(v.cameraWeight(9), lessThan(.2));
      const view = Size(320, 240);
      const clamped = Offset(112, 120);
      final Offset near = vistas.follow(clamped, const Offset(112, 20), view);
      expect(near.dy, lessThan(clamped.dy));
      final Offset far = vistas.follow(clamped, const Offset(112, 240), view);
      expect(far, clamped);
    });
  });

  group('Water bodies', () {
    final Set<Point<int>> cells = {
      for (var x = 1; x < 4; x++)
        for (var y = 1; y < 3; y++) Cell(x, y),
    };
    final water = WaterBodies(6, 4, cells.contains, roundness: .25);

    test('Cells merge into one shape with rounded outer corners', () {
      expect(water.shape.getBounds(), const Rect.fromLTWH(32, 32, 96, 64));
      expect(water.shape.contains(const Offset(33, 33)), isFalse);
      expect(water.shape.contains(const Offset(64, 64)), isTrue);
      expect(WaterBodies(6, 4, cells.contains).shape.contains(const Offset(33, 33)), isTrue);
      expect(water.rows(const Rect.fromLTWH(0, 0, 192, 128)), [const Rect.fromLTWH(32, 32, 96, 32), const Rect.fromLTWH(32, 64, 96, 32)]);
    });

    test('A traced rim respects holes, diagonal pools, wharves and map edges', () {
      const tile = Size(24, 16);
      final island = WaterBodies(5, 5, (p) => p != const Cell(2, 2), tileSize: tile);
      final ({Path water, Path rim}) coast = island.contour();
      expect(coast.water.contains(const Offset(60, 40)), isFalse);
      expect(coast.water.contains(const Offset(12, 8)), isTrue);
      expect(coast.water.computeMetrics(), hasLength(2));
      expect(coast.rim.getBounds(), const Rect.fromLTWH(48, 32, 24, 16));
      expect(island.contour(hardBank: (_) => true).rim.computeMetrics(), isEmpty);
      final pools = WaterBodies(4, 4, (p) => p == const Cell(1, 1) || p == const Cell(2, 2), tileSize: tile);
      final Path mask = pools.contour().water;
      expect(mask.computeMetrics(), hasLength(2));
      expect(mask.contains(const Offset(25, 17)), isFalse);
      expect(pools.contour(bevel: 0).water.contains(const Offset(25, 17)), isTrue);
      expect(() => pools.contour(bevel: .7), throwsArgumentError);
    });

    test('The shore lists each side that touches land', () {
      final List<(Cell, Facing, Cell)> shore = water.shore(const Rect.fromLTWH(0, 0, 192, 128)).toList();
      expect(shore, hasLength(10));
      expect(shore, contains((const Cell(1, 1), Facing.left, const Cell(0, 1))));
      final recorder = PictureRecorder();
      water.paintFoam(Canvas(recorder), time: 1, view: const Rect.fromLTWH(0, 0, 192, 128), foam: (land) => land.y == 0 ? const Color(0xffffffff) : null);
      recorder.endRecording().dispose();
    });
  });

  test('Lanes follow cell centres and refuse diagonals', () {
    const painter = LanePainter();
    final Path path = painter.path([
      [(0, 0), (3, 0), (3, 2.5)],
    ]);
    expect(path.getBounds(), const Rect.fromLTWH(16, 16, 96, 80));
    expect(
      () => painter.path([
        [(0, 0), (1, 1)],
      ]),
      throwsArgumentError,
    );
    final Path land = painter.land(4, 3, (x, y) => x < 2);
    expect(land.getBounds(), const Rect.fromLTWH(0, 0, 64, 96));
    final recorder = PictureRecorder();
    final materials = PictureRecorder();
    final canvas = Canvas(recorder);
    painter.paint(
      canvas,
      [
        [(0, 0), (3, 0)],
      ],
      LaneStyle.paved,
      clip: land,
      materials: Canvas(materials),
    );
    painter.paint(canvas, [
      [(0, 1), (3, 1)],
    ], LaneStyle.dirt);
    recorder.endRecording().dispose();
    materials.endRecording().dispose();
  });

  testWidgets('Sprite shadows fade with daylight and lamp distance', (tester) async {
    await tester.runAsync(() async {
      final Image sprite = await renderToImage(const Size(8, 16), (c, s) => c.drawRect(Offset.zero & s, Paint()..color = const Color(0xffff0000)));
      Future<int> darkened(void Function(Canvas canvas) paint) async {
        final Image image = await renderToImage(const Size(64, 64), (c, s) {
          c.drawRect(Offset.zero & s, Paint()..color = const Color(0xffffffff));
          paint(c);
        });
        final Uint8List bytes = (await image.toByteData())!.buffer.asUint8List();
        var n = 0;
        for (var i = 0; i < bytes.length; i += 4) {
          if (bytes[i] < 250) {
            n++;
          }
        }
        return n;
      }

      final noon = SpriteShadows(hour: 12);
      final night = SpriteShadows(hour: 0, daylight: 0);
      const src = Rect.fromLTWH(0, 0, 8, 16);
      expect(await darkened((c) => noon.castShadow(c, sprite, src, const Offset(32, 40), const Size(8, 16))), greaterThan(10));
      expect(await darkened((c) => night.castShadow(c, sprite, src, const Offset(32, 40), const Size(8, 16))), 0);
      const lamp = Light(Offset(32, 20), 80, 1);
      const beside = Light(Offset(12, 40), 80, 1);
      expect(await darkened((c) => night.lampShadow(c, sprite, src, const Offset(32, 40), const Size(8, 16), beside)), greaterThan(10));
      expect(await darkened((c) => night.lampShadow(c, sprite, src, const Offset(32, 40), const Size(8, 16), lamp)), greaterThan(10));
      expect(await darkened((c) => night.lampShadow(c, sprite, src, const Offset(32, 40), const Size(8, 16), const Light(Offset(500, 500), 80, 1))), 0);
      expect(await darkened((c) => noon.shade(c, const Offset(32, 32), 10, 5)), greaterThan(10));
    });
  });

  test('Interior fixtures skip what is off screen and cap the lights', () {
    final lights = <Light>[];
    final room = InteriorLight(lights, const Rect.fromLTWH(0, 0, 320, 240), maxLights: 3);
    expect(room.fixture(const Offset(1000, 10), 40, 1, const Color(0xffffffff)), isFalse);
    expect(room.row(const Offset(20, 20), const Offset(300, 20), 70, 40, 1, const Color(0xffffe0a0), flame: true), 3);
    expect(lights.map((l) => l.pulse).toSet(), {Pulse.candle});
    final recorder = PictureRecorder();
    InteriorLight.shaft(Canvas(recorder), const Offset(40, 0), 120, 30, const Color(0x40ffffff), drift: -20);
    recorder.endRecording().dispose();
  });

  group('Strategy planner', () {
    test('Score layers preserve slot and draw order and skip forbidden slots', () {
      final visited = <String>[];
      final layered = StrategyPlanner<String, int, void>([
        Strategy('first', (c, _) {
          visited.add('first ${c.action}');
          return c.action == 'c' ? double.negativeInfinity : 4;
        }),
        Strategy.running('second', (c, _, score) {
          visited.add('second ${c.action}');
          return score / 2;
        }),
      ]);
      final List<double> scores = layered.scoreLayers(
        [
          for (final action in ['a', 'b', 'c', 'd']) (action: action, target: 1),
        ],
        null,
        eligible: (c) => c.action != 'b',
      );
      expect(scores, [156, double.negativeInfinity, double.negativeInfinity, 156]);
      expect(visited, ['first a', 'first c', 'first d', 'second a', 'second d']);
      expect(layered.rank(['a'], (_) => [1], null).single.score, 156);
    });

    final planner = StrategyPlanner<String, String, int>([
      Strategy('no healing at full health', (c, health) => c.action == 'heal' && health == 100 ? double.negativeInfinity : null),
      Strategy('strike the weak', (c, _) => c.action == 'strike' && c.target == 'weak' ? 30 : null),
      Strategy('spread', (c, _) => c.action == 'storm' ? 25 : null),
    ], tolerance: 6);
    Iterable<String> targets(String action) => action == 'heal' ? ['self'] : ['weak', 'strong'];

    test('Options are scored per target and explained', () {
      final List<ScoredChoice<String, String>> ranked = planner.rank(['heal', 'strike', 'storm'], targets, 100);
      expect(ranked.first.choice, (action: 'strike', target: 'weak'));
      expect(ranked.first.contributions, {'strike the weak': 30});
      expect(ranked.last.forbidden, isTrue);
    });

    test('Close options are drawn at random, forbidden ones never', () {
      final Set<PlannedChoice<String, String>?> picks = {
        for (var seed = 0; seed < 30; seed++) planner.choose(['heal', 'strike', 'storm'], targets, 100, Random(seed)),
      };
      expect(picks, {
        (action: 'strike', target: 'weak'),
        (action: 'storm', target: 'weak'),
        (action: 'storm', target: 'strong'),
      });
      expect(planner.choose(['heal'], targets, 100, Random(1)), isNull);
    });
  });

  group('Contact book', () {
    test('Serialised contact draws survive two restores with different constructor seeds', () {
      ContactBook<int> makeBook(int seed) => ContactBook<int>(
        [
          for (final id in ['a', 'b', 'c'])
            Contact(
              id,
              const [
                ContactMessage<int>('news', trigger: MessageTrigger.incoming, chance: .42),
              ],
              reply: 'hello',
              cooldown: 0,
            ),
        ],
        seed: seed,
        interval: 1,
      );
      final ContactBook<int> original = makeBook(17)
        ..meet('a')
        ..meet('b');
      original.tick(1, 0);
      final Map<String, Object?> snapshot = original.toJson();
      original.meet('c');
      final ContactBook<int> restored = makeBook(44)..load(snapshot);
      expect(restored.known, ['a', 'b']);
      final ContactBook<int> copy = makeBook(32)..load(restored.toJson());
      expect(copy.chooseCaller(previous: 'a', random: Random(5)), 'b');
      expect(copy.chooseCaller(previous: 'b', eligible: (id) => id == 'b', random: Random(5)), 'b');
      expect(copy.match('a', MessageTrigger.incoming, 0, roll: (p) => p == .42)?.message, 'news');
      expect([for (var i = 0; i < 50; i++) copy.tick(1, 0)], [for (var i = 0; i < 50; i++) restored.tick(1, 0)]);
    });

    final night = Condition<int>((badges) => badges >= 2);
    ContactBook<int> book() => ContactBook<int>(
      [
        Contact(
          'ana',
          [
            ContactMessage('ana.gift', once: true, condition: night),
            const ContactMessage('ana.news', trigger: MessageTrigger.incoming, chance: .5),
            const ContactMessage('ana.late', hours: (22, 4)),
          ],
          reply: 'ana.hello',
          cooldown: 300,
        ),
        const Contact('bo', [ContactMessage('bo.rumour', trigger: MessageTrigger.incoming)], reply: 'bo.hello'),
      ],
      interval: 60,
      seed: 7,
    );

    test('Calling picks the first matching message, once when asked', () {
      final ContactBook<int> b = book()..meet('ana');
      expect(b.call('ana', 3).message, 'ana.gift');
      expect(b.call('ana', 3).message, 'ana.hello');
      expect(b.call('ana', 3, hour: 23).message, 'ana.late');
      expect(b.call('ana', 3, hour: 2).message, 'ana.late');
      expect(() => b.meet('nobody'), throwsArgumentError);
    });

    test('Incoming calls respect the interval, cooldowns and availability', () {
      final ContactBook<int> b = book()
        ..meet('ana')
        ..meet('bo');
      final calls = <Delivery>[];
      for (var i = 0; i < 60; i++) {
        final Delivery? d = b.tick(10, 0, available: i % 7 != 0);
        if (d != null) {
          calls.add(d);
        }
      }
      expect(calls, isNotEmpty);
      expect(calls.every((d) => d.trigger == MessageTrigger.incoming), isTrue);
      for (final id in ['ana', 'bo']) {
        final List<int> times = [
          for (final (i, d) in calls.indexed)
            if (d.contact == id) i,
        ];
        expect(times.toSet().length, times.length);
      }
    });

    test('A reloaded book makes the same draws', () {
      final ContactBook<int> a = book()
        ..meet('ana')
        ..meet('bo');
      for (var i = 0; i < 20; i++) {
        a.tick(10, 0);
      }
      final ContactBook<int> b = book()..load(a.toJson());
      expect(b.known, ['ana', 'bo']);
      final List<Delivery?> next = [for (var i = 0; i < 40; i++) a.tick(10, 0)];
      final List<Delivery?> again = [for (var i = 0; i < 40; i++) b.tick(10, 0)];
      expect(again, next);
    });
  });
}
