import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon/testing.dart';

String _tmx(int side) =>
    '''<?xml version="1.0" encoding="UTF-8"?>
<map version="1.10" orientation="orthogonal" renderorder="right-down" width="$side" height="$side" tilewidth="16" tileheight="16" infinite="0" nextlayerid="2" nextobjectid="1">
 <tileset firstgid="1" name="ground" tilewidth="16" tileheight="16" tilecount="4" columns="2">
  <image source="ground.png" width="32" height="32"/>
 </tileset>
 <layer id="1" name="ground" width="$side" height="$side">
  <data encoding="csv">${List.filled(side * side, '1').join(',')}</data>
 </layer>
</map>''';

Image _square(int size, Color color) {
  final recorder = PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), Paint()..color = color);
  return recorder.endRecording().toImageSync(size, size);
}

Future<int> _count(Size size, void Function(Canvas canvas) paint, bool Function(int r, int g, int b, int a) match) async => countPixels(await paintPixels(size, paint), match);

void main() {
  group('Budgeted map baking', () {
    test('Missing foreground needs no texture, empty cells still yield to the scheduler', () async {
      final String empty = _tmx(16).replaceFirst(List.filled(256, '1').join(','), List.filled(256, '0').join(','));
      final TiledField field = await TiledField.load(empty, (_) async => '');
      final renderer = TiledRenderer(field, {});
      addTearDown(renderer.dispose);
      expect(renderer.hasAbove, isFalse);
      expect(renderer.textureBytes, 256 * 256 * 4);
      final TiledBake bake = renderer.bake(above: false);
      expect(bake.advance(budget: Duration.zero), isFalse);
      expect(bake.advance(), isTrue);
      bake.publish();
      expect(renderer.ready, isTrue);
      expect(await renderer.warm(), isTrue);
      expect(renderer.textureBytes, 256 * 256 * 4);
      expect(bake.publish, throwsStateError);
    });

    test('Block windows retain a margin, follow the camera and clamp the last page', () async {
      const map = Size(1600, 1536);
      final Rect first = tileWindow(map, const Rect.fromLTWH(0, 10, 350, 240));
      expect(first, const Rect.fromLTWH(0, 0, 512, 512));
      expect(tileWindow(map, const Rect.fromLTWH(110, 30, 350, 240), current: first), same(first));
      final Rect next = tileWindow(map, const Rect.fromLTWH(145, 30, 350, 240), current: first);
      expect(next.right, 1024);
      final Rect last = tileWindow(map, const Rect.fromLTWH(1400, 1370, 500, 300), current: next);
      expect(last, const Rect.fromLTRB(1024, 1024, 1600, 1536));
      expect(tileWindow(map, const Rect.fromLTWH(1600, 0, 100, 100)), Rect.zero);
      final rec = PictureRecorder();
      Canvas(rec).drawRect(last, Paint()..color = const Color(0xff00ff00));
      final Picture source = rec.endRecording();
      final Image image = rasterizeWindow(source, last);
      source.dispose();
      expect(image.width, 576);
      expect(image.height, 512);
      final ByteData bytes = (await image.toByteData())!;
      expect(bytes.getUint8(1), 255);
      expect(bytes.getUint8(bytes.lengthInBytes - 3), 255);
      image.dispose();
    });

    testWidgets('A bake records one stride per empty budget and publishes only at the end', (tester) async {
      final TiledField field = await TiledField.load(_tmx(16), (_) async => '');
      final Image sprite = _square(32, const Color(0xff00ff00));
      final renderer = TiledRenderer(field, {'ground.png': sprite});
      final TiledBake bake = renderer.bake(above: false);
      expect(identical(renderer.bake(above: false), bake), isTrue);
      var calls = 1;
      while (!bake.advance(budget: Duration.zero)) {
        calls++;
        expect(renderer.ready, isFalse);
      }
      expect(calls, 256 ~/ TiledBake.stride + 1);
      expect(() => TiledRenderer(field, {}).bake(above: true).publish(), throwsStateError);
      final Image below = bake.publish();
      expect(identical(renderer.below, below), isTrue);
      renderer.dispose();
      sprite.dispose();
    });

    testWidgets('Reading a layer finishes a pending bake, and warm composes the rest', (tester) async {
      final TiledField field = await TiledField.load(_tmx(16), (_) async => '');
      final renderer = TiledRenderer(field, {});
      renderer.bake(above: false).advance(budget: Duration.zero);
      expect(renderer.below.width, 256);
      final Future<bool> warm = renderer.warm(budget: Duration.zero);
      for (var i = 0; i < 8; i++) {
        await tester.pump();
      }
      expect(await warm, isTrue);
      expect(renderer.ready, isTrue);
      renderer.dispose();
    });

    testWidgets('A cancelled warm publishes nothing', (tester) async {
      final TiledField field = await TiledField.load(_tmx(16), (_) async => '');
      final Image sprite = _square(32, const Color(0xff00ff00));
      final renderer = TiledRenderer(field, {'ground.png': sprite});
      var stop = false;
      final Future<bool> warm = renderer.warm(budget: Duration.zero, cancelled: () => stop);
      stop = true;
      await tester.pump();
      expect(await warm, isFalse);
      expect(renderer.ready, isFalse);
      renderer.dispose();
      sprite.dispose();
    });

    testWidgets('Pinned maps survive eviction', (tester) async {
      final TiledField field = await TiledField.load(_tmx(2), (_) async => '');
      final cache = TiledCache<String>(capacity: 1);
      addTearDown(cache.clear);
      final a = TiledRenderer(field, {});
      cache['a'] = a;
      cache.pin(['a']);
      cache['b'] = TiledRenderer(field, {});
      expect(cache['a'], same(a));
      cache.pin(const []);
      cache['c'] = TiledRenderer(field, {});
      expect(cache['a'], isNull);
      expect(() => a.below, throwsStateError);
    });
  });

  test('Preload order pins the view and ranks the seams ahead', () {
    final links = MapLinks<String>(
      {'town': (10, 10), 'north': (10, 10), 'south': (10, 10), 'east': (10, 10)},
      [
        (from: 'town', side: Facing.up, low: 0, high: 9, to: 'north', shift: 0),
        (from: 'town', side: Facing.down, low: 0, high: 9, to: 'south', shift: 0),
        (from: 'town', side: Facing.right, low: 0, high: 9, to: 'east', shift: 0),
      ],
    );
    final vistas = MapVistas<String>('town', links);
    const view = Rect.fromLTWH(32, 64, 192, 192);
    final ({List<String> ahead, Set<String> visible}) up = vistas.preloadOrder(view, facing: Facing.up);
    expect(up.visible, {'town'});
    expect(up.ahead.first, 'north');
    expect(vistas.preloadOrder(view, facing: Facing.down).ahead.first, 'south');
    expect(vistas.preloadOrder(const Rect.fromLTWH(160, -8, 192, 192)).visible, {'town', 'east', 'north'});
  });

  group('Coastlines', () {
    final Set<Cell> pond = {
      for (var x = 2; x < 6; x++)
        for (var y = 2; y < 5; y++) Cell(x, y),
    };
    final bodies = WaterBodies(8, 7, pond.contains);

    testWidgets('One outline drives the bank and the foam', (tester) async {
      await tester.runAsync(() async {
        final coast = Coastline.of(bodies);
        expect(coast.water.contains(const Offset(128, 112)), isTrue);
        expect(coast.water.contains(const Offset(20, 20)), isFalse);
        expect(coast.rim.computeMetrics().fold(0.0, (n, m) => n + m.length), greaterThan(400));
        bool sand(int r, int g, int b, int a) => a > 0 && r > 200 && g > 150 && b < 200;
        final int bank = await _count(const Size(256, 224), (c) => coast.paintBank(c, CoastStyle.beach), sand);
        expect(bank, greaterThan(500));
        // Foam stays inside the water mask.
        final int outside = await _count(const Size(256, 224), (c) {
          coast.paintFoam(c, CoastStyle.beach, time: 1);
          c.drawPath(
            coast.water,
            Paint()
              ..isAntiAlias = false
              ..blendMode = BlendMode.clear,
          );
        }, (r, g, b, a) => a > 0);
        expect(outside, 0);
      });
    });

    test('Authored polygons bevel their turns and close along a boundary', () {
      final square = Coastline.polygon(const [Offset.zero, Offset(100, 0), Offset(100, 100), Offset(0, 100)]);
      expect(square.water.contains(const Offset(1, 1)), isFalse);
      expect(square.water.contains(const Offset(50, 50)), isTrue);
      final shore = Coastline.polygon(const [Offset(0, 50), Offset(60, 50), Offset(60, 0)], open: true, closing: const [Offset(100, 0), Offset(100, 100), Offset(0, 100)]);
      expect(shore.water.contains(const Offset(80, 80)), isTrue);
      expect(shore.water.contains(const Offset(20, 20)), isFalse);
      expect(() => Coastline.polygon(const [Offset.zero, Offset(1, 1)]), throwsArgumentError);
    });

    test('Shallows find quays and scatter pebbles on stony banks', () {
      final shallows = Shallows(bodies, quay: (land) => land.y == 1, stony: (_) => 1);
      expect(shallows.quays, {for (var x = 2; x < 6; x++) Cell(x, 2)});
      final recorder = PictureRecorder();
      shallows.paint(Canvas(recorder), ShallowStyle.sea);
      recorder.endRecording().dispose();
    });
  });

  group('Saves', () {
    const codec = SaveCodec(1);
    Map<String, String> store() => {};

    test('A store falls back to the backup and keeps writes in order', () async {
      final Map<String, String> disk = store();
      final errors = <Object>[];
      SaveStore open() => SaveStore(codec, key: 'game', read: (k) => disk[k], write: (k, v) async => disk[k] = v, onError: errors.add);
      final SaveStore first = open();
      expect(first.load(), isNull);
      expect(first.hasSave, isFalse);
      first.save({'step': 1});
      await first.archive.store(first.slot.raw!);
      first.save({'step': 2});
      await Future<void>.delayed(Duration.zero);
      expect(disk['game'], contains('"step":2'));
      expect(disk['game.backup'], contains('"step":1'));
      disk['game'] = '{broken';
      final SaveStore second = open();
      expect(second.load()!['step'], 1);
      expect(second.recovered, isTrue);
      expect(second.load((data) => throw const FormatException('rejected')), isNull);
      expect(second.invalid, isTrue);
      expect(errors, isNotEmpty);
    });

    test('A restored character moves off a new obstacle, never onto a door', () {
      final FieldMap map = FieldMap.parse(['.....', '.#...', '.....'], {'.': Surface.floor, '#': Surface.wall});
      final collision = FieldCollision(map);
      expect(collision.resumeCell(const Cell(3, 1)), const Cell(3, 1));
      final Cell moved = collision.resumeCell(const Cell(1, 1), avoid: (p) => p == const Cell(1, 0));
      expect(moved.squaredDistanceTo(const Cell(1, 1)), 1);
      expect(moved, isNot(const Cell(1, 0)));
    });
  });

  test('Battle formations spread partners and draw back to front', () {
    const formation = BattleFormation();
    const size = Size(400, 300);
    expect(formation.foot(size, player: true), const Offset(108, 240));
    final Offset left = formation.foot(size, player: false, count: 2);
    final Offset right = formation.foot(size, player: false, slot: 1, count: 2);
    expect(left.dx, lessThan(right.dx));
    expect(right.dy, lessThan(left.dy));
    expect(() => formation.foot(size, player: true, slot: 2, count: 2), throwsRangeError);
    final List<({Offset foot, bool player, int slot})> order = formation.order(size, players: 2, opponents: 2);
    expect([for (final e in order) (e.player, e.slot)], [(false, 1), (false, 0), (true, 1), (true, 0)]);
    final List<BackdropLayer> layers = BattleSet<String>(behind: [BackdropLayer.live('sky', (_, _, _) {})], front: [BackdropLayer.live('leaves', (_, _, _) {})], floor: 'grass').layers((_, _, _) {});
    expect([for (final l in layers) l.name], ['sky', 'fighters', 'leaves']);
  });

  testWidgets('Rock relief follows ledges and leaves reserved cells alone', (tester) async {
    await tester.runAsync(() async {
      final FieldMap map = FieldMap.parse(['####', '####', '....'], {'.': Surface.floor, '#': Surface.wall});
      final relief = RockRelief(4, 3, rock: (p) => map.at(p) == Surface.wall, open: map.walkable, reserved: (p) => p == const Cell(3, 1));
      expect(relief.ledges().toList(), [(0, 2, 1)]);
      final int painted = await _count(const Size(128, 96), (c) => relief.paint(c, RockPalette.granite, cold: true), (r, g, b, a) => a > 0);
      expect(painted, greaterThan(1000));
      final int reserved = await _count(const Size(128, 96), (c) {
        relief.paint(c, RockPalette.granite);
        c.drawRect(const Rect.fromLTWH(0, 0, 96, 96), Paint()..blendMode = BlendMode.clear);
      }, (r, g, b, a) => a > 0);
      expect(reserved, lessThan(200));
    });
  });
}
