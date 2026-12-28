import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon/testing.dart';

const tmx = '''<?xml version="1.0" encoding="UTF-8"?>
<map version="1.10" orientation="orthogonal" renderorder="right-down" width="4" height="3" tilewidth="16" tileheight="16" infinite="0" nextlayerid="4" nextobjectid="3">
 <tileset firstgid="1" name="ground" tilewidth="16" tileheight="16" tilecount="4" columns="2">
  <image source="ground.png" width="32" height="32"/>
  <tile id="1"><properties><property name="surface" value="water"/></properties></tile>
  <tile id="3"><properties><property name="level" type="int" value="-1"/></properties></tile>
  <tile id="2"><properties><property name="level" type="int" value="1"/></properties></tile>
 </tileset>
 <layer id="1" name="ground" width="4" height="3">
  <data encoding="csv">1,1,2,2,1,3,3,1,1,1,1,1</data>
 </layer>
 <layer id="2" name="collision" width="4" height="3">
  <data encoding="csv">0,0,0,4,0,0,0,0,0,0,0,0</data>
 </layer>
 <layer id="3" name="roofs" width="4" height="3">
  <properties><property name="above" type="bool" value="true"/></properties>
  <data encoding="csv">0,0,0,0,0,0,0,0,4,0,0,0</data>
 </layer>
 <objectgroup id="4" name="objects">
  <object id="1" name="door" type="portal" x="16" y="32" width="16" height="16">
   <properties><property name="to" value="house"/><property name="exitX" type="int" value="2"/><property name="exitY" type="int" value="5"/></properties>
  </object>
  <object id="2" name="sign" type="sign" x="48" y="32" width="16" height="16"/>
 </objectgroup>
</map>''';

Image _square(int size, Color color) {
  final recorder = PictureRecorder();
  Canvas(
    recorder,
  ).drawRect(Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()), Paint()..color = color);
  return recorder.endRecording().toImageSync(size, size);
}

void main() {
  group('Tiled', () {
    test('reads surfaces, levels, collisions, portals and objects', () async {
      final TiledField field = await TiledField.load(tmx, (_) async => throw UnimplementedError());
      final FieldMap map = field.map;
      expect((map.width, map.height, field.tileSize), (4, 3, 16));
      expect(map.at(const Cell(2, 0)), Surface.water);
      expect(map.at(const Cell(3, 0)), Surface.wall);
      expect(map.at(const Cell(0, 0)), Surface.floor);
      expect(map.grid.level(const Cell(1, 1)), 1);
      expect(map.grid.level(const Cell(3, 0)), -1);
      expect(field.portals.single, (cell: const Cell(1, 2), to: 'house', exit: const Cell(2, 5)));
      expect(field.objects, {const Cell(3, 2): 'sign'});
      expect(field.objectsOf('sign').length, 1);
      expect(field.propertyAt<int>(const Cell(1, 1), 'level'), 1);
      expect(field.cellsWith('surface', 'water'), {const Cell(2, 0), const Cell(3, 0)});
    });

    test('map links and covered passages preserve one-way crossings and override tile heights', () async {
      final String source = tmx.replaceFirst(
        ' <tileset',
        ''' <properties><property name="spatial">{"levels":[[2,1,-1]],"links":[[0,1,1,1]],"passages":[[2,1]]}</property></properties>
 <tileset''',
      );
      final TiledField field = await TiledField.load(source, (_) async => '');
      final FieldGrid grid = field.map.grid;
      expect(grid.allows(const Cell(0, 1), const Cell(1, 1)), isTrue);
      expect(grid.allows(const Cell(1, 1), const Cell(0, 1)), isFalse);
      expect(grid.level(const Cell(1, 1)), 1);
      expect(grid.level(const Cell(2, 1)), -1);
      expect(grid.passages, {const Cell(2, 1)});
    });

    test('rectangular cells agree across portals, feet, blockers and both layers', () async {
      final String source = tmx.replaceFirst('tileheight="16"', 'tileheight="32"').replaceAll('y="32" width="16" height="16"', 'y="64" width="16" height="32"');
      final TiledField field = await TiledField.load(source, (_) async => '');
      final TileMetrics metrics = field.metrics;
      expect(field.portals.single.cell, const Cell(1, 2));
      expect(field.objects, {const Cell(3, 2): 'sign'});
      final Point<double> box = const CellBox(Cell(2, 1), 2, 1).foot(metrics: metrics);
      expect(box, const Point<double>(48, 61));
      final FieldObject tree = const FieldShape('tree', 32, 48, baseWidth: 32, baseDepth: 20).at(box, metrics: metrics);
      expect(tree.cell, const Cell(3, 1));
      expect(tree.occupied, [const Cell(2, 1), const Cell(3, 1)]);
      expect(TileMetrics(48, 16).foot(const Cell(2, 1)), const Point<double>(120, 30.5));
      expect(() => TileMetrics(0, 16), throwsArgumentError);
      final Image sprite = _square(32, const Color(0xff00ff00));
      final TiledRenderer renderer = await TiledRenderer.load(field, (_) async => sprite);
      addTearDown(sprite.dispose);
      addTearDown(renderer.dispose);
      expect(renderer.cellSize, const Size(16, 32));
      expect(renderer.size, const Size(64, 96));
      expect(renderer.below.height, 96);
      final ByteData pixels = (await renderer.above.toByteData())!;
      int alpha(int y) => pixels.getUint8((y * 64 + 4) * 4 + 3);
      expect(alpha(40), 0);
      expect(alpha(72), 0);
      expect(alpha(88), 255);
    });

    testWidgets('The travel direction selects the two-layer neighbour that fits', (tester) async {
      final TiledField field = await TiledField.load(tmx, (_) async => '');
      final Image sprite = _square(32, const Color(0xff00ff00));
      TiledRenderer make() => TiledRenderer(field, {'ground.png': sprite});
      final cache = TiledCache<String>(capacity: 2);
      final TilePreloadPlan<String> plan = TilePreloadPlan(
        'home',
        [
          ('west', const Rect.fromLTWH(-64, 0, 64, 48)),
          ('east', const Rect.fromLTWH(64, 0, 64, 48)),
        ],
        view: const Rect.fromLTWH(0, 0, 64, 48),
        margin: 32,
        heading: const Offset(36, 0),
      );
      cache['home'] = make();
      final Future<void> warm = cache.preloadView(plan, (key) async => make());
      await tester.pump();
      await tester.pump();
      await warm;
      expect(cache.pinned, {'home'});
      expect(cache['west'], isNull);
      expect(cache['east']!.hasAbove, isTrue);
      expect(cache['east']!.ready, isTrue);
      cache.clear();
      sprite.dispose();
    });

    testWidgets('Preload is progressive, bounded and cancelled by cache disposal', (tester) async {
      final TiledField field = await TiledField.load(tmx, (_) async => '');
      final Image sprite = _square(32, const Color(0xff00ff00));
      TiledRenderer make() => TiledRenderer(field, {'ground.png': sprite});
      final cache = TiledCache<String>(capacity: 2);
      final TiledRenderer here = make();
      cache['here'] = here;
      final TiledRenderer old = make();
      cache['old'] = old;
      final requested = <String>[];
      late TiledRenderer last;
      Future<TiledRenderer> load(String key) async {
        requested.add(key);
        return last = make();
      }

      final Future<void> warm = cache.preload('here', ['here', 'north', 'south'], load);
      expect(requested, isEmpty);
      await tester.pump();
      expect(requested, ['north']);
      expect(cache['north'], isNull);
      await tester.pump();
      await warm;
      expect(cache['north'], same(last));
      expect(cache['here'], same(here));
      expect(() => old.below, throwsStateError);
      expect(requested, ['north']);
      final Future<void> interrupted = cache.preload('here', ['south'], load);
      await tester.pump();
      expect(requested, ['north', 'south']);
      cache.clear();
      await tester.pump();
      await interrupted;
      expect(cache['south'], isNull);
      expect(() => last.above, throwsStateError);
      sprite.dispose();
    });

    testWidgets('A byte budget protects the current map and skips oversized preloads', (tester) async {
      final TiledField field = await TiledField.load(tmx, (_) async => '');
      TiledRenderer make() => TiledRenderer(field, {});
      final TiledRenderer first = make();
      expect(first.textureBytes, 64 * 48 * 8);
      final cache = TiledCache<String>(maxBytes: first.textureBytes + 1);
      addTearDown(cache.clear);
      cache['a'] = first;
      final TiledRenderer unwanted = make();
      final Future<void> warm = cache.preload('a', ['b'], (_) async => unwanted);
      await tester.pump();
      await warm;
      expect(cache['a'], same(first));
      expect(() => unwanted.below, throwsStateError);
      expect(cache.textureBytes, first.textureBytes);
      cache['b'] = make();
      expect(cache['a'], isNull);
      expect(() => first.below, throwsStateError);
      expect(() => TiledCache<int>(maxBytes: -1), throwsRangeError);
    });

    test('composes the layers below and above the characters', () async {
      final TiledField field = await TiledField.load(tmx, (_) async => '');
      final TiledRenderer renderer = await TiledRenderer.load(
        field,
        (_) async => _square(32, const Color(0xff00ff00)),
      );
      expect((renderer.below.width, renderer.below.height), (64, 48));
      final ByteData above = (await renderer.above.toByteData())!;
      int alpha(int x, int y) => above.getUint8((y * 64 + x) * 4 + 3);
      expect(alpha(4, 36), 255);
      expect(alpha(40, 4), 0);
      final cache = TiledCache<String>(capacity: 1);
      cache['a'] = renderer;
      expect(cache['a'], same(renderer));
    });
  });

  test('Objects block their base cells only', () {
    const tree = FieldShape('tree', 64, 96, baseWidth: 40, baseDepth: 20, cover: Cover.face);
    final FieldObject obj = tree.at(const Point(64, 95));
    expect(obj.occupied.toSet(), {const Cell(1, 2), const Cell(2, 2)});
    expect(obj.cell, const Cell(2, 2));
    const box = CellBox(Cell(2, 3), 2, 1);
    expect(box.cells.toList(), [const Cell(2, 3), const Cell(3, 3)]);
    expect(box.foot(), const Point(96.0, 125.0));
  });

  test('Neighbourhoods see across seams', () {
    final links = MapLinks<String>(
      {'town': (4, 4), 'route': (4, 6)},
      [(from: 'town', side: Facing.up, low: 0, high: 3, to: 'route', shift: 0)],
    );
    final near = MapNeighborhood<String, String>(
      'town',
      links,
      terrain: (map, p) => '$map ${p.x},${p.y}',
      outside: 'void',
    );
    expect(near.at(const Cell(1, -1)), 'route 1,5');
    expect(near.at(const Cell(1, 2)), 'town 1,2');
    expect(near.at(const Cell(-1, 2)), 'void');
  });

  group('Staging', () {
    test('walks along segments, then faces the final direction', () {
      final walk = StageWalk(
        [const Cell(0, 0), const Cell(2, 0), const Cell(2, 1)],
        Facing.up,
        delay: .5,
      );
      expect(walk.cells.length, 4);
      expect(walk.duration, closeTo(.98, 1e-9));
      expect((walk.at(.2).from, walk.at(.2).moving), (const Cell(0, 0), false));
      final StagePose mid = walk.at(.5 + .16 * 1.5);
      expect((mid.from, mid.to, mid.facing), (const Cell(1, 0), const Cell(2, 0), Facing.right));
      expect(walk.at(5).facing, Facing.up);
      expect(walk.behind(const Cell(-1, 0)).cells.last, const Cell(2, 0));
      expect(() => StageWalk([const Cell(0, 0), const Cell(1, 1)], Facing.up), throwsArgumentError);
    });

    test('scenes end with their longest walk', () {
      final StageScene<String> scene = StageScene({
        'a': StageWalk([const Cell(0, 0), const Cell(0, 3)], Facing.down),
        'b': StageTurns(const Cell(5, 5), [Facing.left, Facing.up]),
      });
      expect(scene.tick(.3), isFalse);
      expect(scene.pose('b')!.facing, Facing.up);
      expect(scene.tick(1), isTrue);
      expect(scene.pose('a')!.from, const Cell(0, 3));
    });
  });

  test('Battle films round-trip and play back', () {
    final film = BattleFilm<String>(metadata: {'place': 'meadow'}, limit: 3);
    expect(
      [film.record('a'), film.record('b'), film.record('c'), film.record('d')],
      [true, true, true, false],
    );
    final BattleFilm<String> copy = BattleFilm.fromJson(film.toJson((f) => f), (j) => j as String);
    final FilmPlayer<String> player = FilmPlayer(copy, frameDuration: 1);
    player.tick(1.2);
    expect((player.frame, player.previous), ('b', 'a'));
    player.seek(10);
    expect(player.finished, isTrue);
    expect(
      () => BattleFilm.fromJson({'version': 1, 'metadata': {}, 'frames': []}, (j) => j),
      throwsFormatException,
    );
  });

  test('Settings persist and survive corrupted values', () {
    final store = MemorySettingsStore();
    final settings = GameSettings(store, Ambience());
    settings.update((s) {
      s.music = false;
      s.extra['battleAnimations'] = false;
    });
    settings.toggle(VisualEffect.bloom, false);
    final again = GameSettings(store, Ambience());
    expect(again.music, isFalse);
    expect(again.extra['battleAnimations'], isFalse);
    expect(again.ambience.has(VisualEffect.bloom), isFalse);
    store.values['settings'] = '{not json';
    expect(GameSettings(store, Ambience()).music, isTrue);
  });

  test('Routes parse and walk with a turn first', () async {
    expect(parseRoute('2R U'), [Facing.right, Facing.right, Facing.up]);
    Facing facing = Facing.down;
    final presses = <Facing>[];
    await walkRoute(parseRoute('2R'), (d) async {
      presses.add(d);
      facing = d;
    }, facing: () => facing);
    expect(presses.length, 3);
  });

  test('Backdrops rasterise still planes once', () {
    var still = 0;
    var live = 0;
    final backdrop = ParallaxBackdrop(artHeight: 60);
    final layers = [
      BackdropLayer.still('sky', .5, (c, w) => still++),
      BackdropLayer.live('fighters', (c, size, pan) => live++),
    ];
    for (var i = 0; i < 3; i++) {
      backdrop.draw(
        Canvas(PictureRecorder()),
        const Size(320, 180),
        layers,
        key: 'meadow',
        pan: i * 4.0,
      );
    }
    expect((still, live), (1, 3));
    backdrop.dispose();
  });

  test('Field scenes cut actors out of covering scenery', () async {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final scene = FieldScene(canvas, cutoutOpacity: 1);
    final Image sprite = _square(32, const Color(0xffff0000));
    scene.actor(10, sprite, const Rect.fromLTWH(0, 0, 32, 32), const Rect.fromLTWH(0, 0, 32, 32));
    scene.scenery(20, const Rect.fromLTWH(0, 0, 32, 32), () {
      canvas.drawRect(const Rect.fromLTWH(0, 0, 32, 32), Paint()..color = const Color(0xff0000ff));
    }, cover: Cover.pole);
    scene.draw();
    final Image image = recorder.endRecording().toImageSync(32, 32);
    final ByteData pixels = (await image.toByteData())!;
    Color at(int x, int y) {
      final int i = (y * 32 + x) * 4;
      return Color.fromARGB(
        255,
        pixels.getUint8(i),
        pixels.getUint8(i + 1),
        pixels.getUint8(i + 2),
      );
    }

    expect(at(16, 2).r, greaterThan(.9)); // the head shows through the post
    expect(at(16, 31).b, greaterThan(.9)); // the post hides the feet
  });
}
