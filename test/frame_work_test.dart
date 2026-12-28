import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Adaptive lighting drops on sustained overload and recovers conservatively', () {
    final quality = AdaptiveResolution();
    void feed(int count, int micros) {
      for (var i = 0; i < count; i++) {
        quality.sample(Duration(microseconds: micros));
      }
    }

    feed(1, 100000);
    feed(59, 12000);
    expect(quality.scale, 1);
    feed(60, 19000);
    expect(quality.scale, .875);
    feed(600, 24000);
    expect(quality.scale, .5);
    feed(179, 8000);
    expect(quality.scale, .5);
    feed(1, 8000);
    expect(quality.scale, .625);
    feed(900, 8000);
    expect(quality.scale, 1);
    final env = Ambience()
      ..renderScale = .75
      ..autoRenderScale = true;
    final store = MemorySettingsStore();
    GameSettings(store, env).update((settings) => settings.music = false);
    final restored = Ambience();
    GameSettings(store, restored);
    expect(restored.autoRenderScale, isTrue);
    expect(restored.renderScale, .75);
    restored.restore(Ambience().toJson());
    expect(restored.autoRenderScale, isFalse);
  });

  test('A held step spends the full frame without stopping at a tile', () {
    for (final hz in [30, 60, 90, 120, 144]) {
      var progress = 0.0;
      var arrivals = 0;
      for (var frame = 1; frame <= hz * 2; frame++) {
        double dt = 1 / hz;
        while (dt > 0) {
          final ({double progress, double remaining}) step = advanceStep(progress, .18, dt);
          dt = step.remaining;
          progress = step.progress;
          if (progress == 1) {
            arrivals++;
            progress = 0;
          }
        }
        expect(arrivals + progress, closeTo(frame / hz / .18, 1e-8));
      }
    }
    expect(() => advanceStep(0, 0, .1), throwsArgumentError);
    expect(() => advanceStep(0, .1, double.nan), throwsArgumentError);
  });

  test('Static anchors keep painter order and support negative map origins', () {
    const List<Offset> points = [Offset(32, 0), Offset(-32, 16), Offset.zero, Offset(16, 0), Offset(3000, 50)];
    final index = FieldIndex<Offset>(points, (p) => p, bucketSize: 16);
    final Iterable<Offset> first = index.visible(const Rect.fromLTRB(-32, 0, 32, 17));
    expect(index.visible(const Rect.fromLTWH(0, 0, 16, 16)), [Offset.zero]);
    expect(first, points.sublist(1, 4));
    expect(index.visible(const Rect.fromLTWH(0, 0, 17, 16)), [Offset.zero, const Offset(16, 0)]);
    expect(index.visible(Rect.zero), isEmpty);
  });

  test('Occupants include both ends of a step and follow replacement and direct edits', () {
    const Cell a = Cell(2, 1);
    const Cell b = Cell(3, 1);
    final crowd = Wanderers<int>();
    final first = Wanderer<int>(1, a);
    final second = Wanderer<int>(2, b);
    crowd
      ..add(first)
      ..add(second);
    expect(crowd.at(a), same(first));
    first
      ..from = a
      ..cell = b;
    expect(crowd.at(a), same(first));
    expect(crowd.at(b), same(first));
    first.from = null;
    expect(crowd.at(a), isNull);
    crowd.add(Wanderer<int>(1, a));
    expect(crowd.at(b), same(second));
    crowd.clear();
    expect(crowd.at(a), isNull);
    expect(crowd.at(b), isNull);
  });

  test('Foam and reflection queries reuse topology and clip runs to the view', () {
    var reads = 0;
    final water = WaterBodies(8, 3, (p) {
      reads++;
      return p.x != 5 && p.y != 2;
    }, tileSize: const Size(12, 8));
    const whole = Rect.fromLTWH(0, 0, 96, 24);
    const visible = Rect.fromLTRB(13, 9, 78, 16);
    final List<(Cell, Facing, Cell)> edges = water.shore(whole).toList();
    expect(water.shore(whole, includeBoundary: true).length, greaterThan(edges.length));
    final int once = reads;
    for (var i = 0; i < 10; i++) {
      expect(water.shore(visible), edges.where((e) => e.$1.y == 1 && e.$1.x >= 1 && e.$1.x <= 6));
      expect(water.rows(visible), [const Rect.fromLTWH(12, 8, 48, 8), const Rect.fromLTWH(72, 8, 12, 8)]);
    }
    expect(reads, once);
  });

  test('Empty masks use a black texel and real masks preserve multiple stamps', () async {
    final depth = DepthMask();
    const screen = Size(64, 32);
    for (var i = 0; i < 2; i++) {
      depth.start();
      final Image empty = depth.finish(screen);
      expect((empty.width, empty.height), (1, 1));
      expect((await empty.toByteData())!.buffer.asUint8List(), [0, 0, 0, 255]);
      empty.dispose();
    }
    depth.start();
    final ink = Paint()..color = depth.tint(.5, sharp: true);
    depth.canvas.drawRect(const Rect.fromLTWH(0, 0, 16, 16), ink);
    depth.canvas.drawRect(const Rect.fromLTWH(48, 0, 16, 16), ink);
    final Image mask = depth.finish(screen);
    expect((mask.width, mask.height), (32, 16));
    final Uint8List bytes = (await mask.toByteData())!.buffer.asUint8List();
    expect(
      [
        for (final x in [4, 16, 28]) bytes[4 * x + 1],
      ],
      [255, 0, 255],
    );
    mask.dispose();
    depth.dispose();
    final maps = SurfaceMaps(screen, bloom: false, shadows: true);
    maps.contact(const Rect.fromLTWH(0, 0, 8, 8));
    expect(maps.finishMaterials(needed: false), isNull);
    expect(maps.finishMaterials(), isNull);
    expect(maps.finishBloom(null), isNull);
  });

  test('Static menus reuse one frame and redraw after resizing, scaling and closing', () async {
    final output = LightingOutput();
    var draws = 0;
    void paint(Canvas canvas, Paint ink) {
      draws++;
      canvas.drawRect(const Rect.fromLTWH(0, 0, 12, 8), ink..color = const Color(0xff00ff00));
    }

    Future<void> frame({bool frozen = true, double scale = 1, double ratio = 2, double width = 12}) async {
      final rec = PictureRecorder();
      output.render(Canvas(rec), Size(width, 8), pixelRatio: ratio, scale: scale, frozen: frozen, paint: paint);
      final Picture picture = rec.endRecording();
      final Image result = await picture.toImage(12, 8);
      final Uint8List bytes = (await result.toByteData())!.buffer.asUint8List();
      expect(bytes[4 * (7 * 12 + 11) + 1], greaterThan(200));
      result.dispose();
      picture.dispose();
    }

    await frame();
    await frame();
    expect(draws, 1);
    await frame(scale: .75);
    await frame(scale: .75, ratio: 1);
    await frame(scale: .75, ratio: 1, width: 16);
    expect(draws, 4);
    await frame(frozen: false);
    await frame(frozen: false);
    expect(draws, 6);
    output.clear();
  });

  test('Resolution is opt-in and survives either settings storage path', () {
    final env = Ambience();
    final Map<String, Object?> old = env.toJson();
    expect(env.renderScale, 1);
    final store = MemorySettingsStore();
    GameSettings(store, env).update((s) => s.ambience.renderScale = .75);
    final restored = Ambience();
    GameSettings(store, restored);
    expect(restored.renderScale, .75);
    restored.restore(env.toJson());
    expect(restored.renderScale, .75);
    restored.restore(old);
    expect(restored.renderScale, 1);
    expect(() => restored.renderScale = 0, throwsArgumentError);
    expect(() => restored.renderScale = double.nan, throwsArgumentError);
  });
}
