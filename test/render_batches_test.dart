import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon/testing.dart';

void main() {
  testWidgets('A rect batch keeps its order, grows and skips empty rectangles', (tester) async {
    await tester.runAsync(() async {
      final batch = RectBatch(1)
        ..add(0, 0, 8, 8, 0xffff0000)
        ..add(4, 0, 4, 8, 0xff0000ff)
        ..add(0, 0, 0, 8, 0xff00ff00)
        ..add(0, 0, 8, 8, 0x0000ff00);
      expect(batch.length, 2);
      final Uint8List px = await paintPixels(const Size(8, 8), batch.draw);
      expect(batch.isEmpty, isTrue);
      expect(px.sublist(0, 4), [255, 0, 0, 255]);
      expect(px.sublist(6 * 4, 6 * 4 + 4), [0, 0, 255, 255]);
      expect(fadeArgb(0x80ffffff, .5), 0x40ffffff);
    });
  });

  testWidgets('Baked layers painted by region match one pass', (tester) async {
    await tester.runAsync(() async {
      const w = 12;
      const h = 9;
      bool wall(Cell p) => p.x == 0 || p.y == 0 || p.x == w - 1 || (p.y == 4 && p.x > 3 && p.x < 8);
      bool water(Cell p) => p.y >= 6 && p.x >= 2 && p.x <= 9;
      bool floor(Cell p) => !wall(p) && !water(p);
      bool deck(Cell p) => p.x == 5 && p.y >= 5 && p.y <= 7;
      final relief = RockRelief(w, h, rock: wall, open: (p) => !wall(p), seed: 4);
      final dressing = GroundDressing();
      const size = Size(w * 32, h * 32);
      final List<Rectangle<int>> regions = [
        for (var y = 0; y < h; y += 4)
          for (var x = 0; x < w; x += 5) Rectangle(x, y, 5, 4),
      ];
      final List<(String, void Function(Canvas, Rectangle<int>?))> layers = [
        ('floor', (c, r) => relief.paintFloor(c, RockPalette.basalt, floor: floor, water: water, veins: true, region: r)),
        ('relief', (c, r) => relief.paint(c, RockPalette.basalt, cold: true, region: r)),
        ('decks', (c, r) => dressing.decks(c, r ?? const Rectangle(0, 0, w, h), deck, TimberStyle.cedar, water: water)),
      ];
      for (final (String name, void Function(Canvas, Rectangle<int>?) paint) in layers) {
        final Uint8List whole = await paintPixels(size, (c) => paint(c, null));
        final Uint8List split = await paintPixels(size, (c) {
          for (final Rectangle<int> r in regions) {
            paint(c, r);
          }
        });
        expect(split, whole, reason: name);
      }
    });
  });

  testWidgets('Snow keeps its mesh until the opacity changes', (tester) async {
    await tester.runAsync(() async {
      final snow = SnowCover.drift(300, 300, side: Facing.left, start: 10, end: 200, roughness: 0, tileSize: const Size.square(1));
      final Uint8List full = await paintPixels(const Size(300, 300), (c) => snow.paint(c, opacity: 1));
      final Uint8List again = await paintPixels(const Size(300, 300), (c) => snow.paint(c, opacity: 1));
      expect(again, full);
      final Uint8List faint = await paintPixels(const Size(300, 300), (c) => snow.paint(c, opacity: .5));
      // Over 65,536 vertices, the mesh is expanded rather than indexed.
      expect(full[(150 * 300 + 2) * 4 + 3], greaterThan(240));
      expect(faint[(150 * 300 + 2) * 4 + 3], inInclusiveRange(120, 135));
      snow.dispose();
    });
  });

  test('Cell hashes are stable and regions cover a map once', () {
    expect(cellHash(3, 4, 7), cellHash(3, 4, 7));
    expect(cellHash(3, 4, 7, 1), isNot(cellHash(3, 4, 7)));
    expect(cellHash(3, 4), inInclusiveRange(0, 0xffff));
    expect({for (var x = 0; x < 64; x++) cellHash(x, 0) % 13}.length, 13);
    expect(cellBounds(10, 8), const Rectangle(0, 0, 10, 8));
    expect(cellBounds(10, 8, const Rectangle(-2, 6, 5, 5)), const Rectangle(0, 6, 3, 2));
    expect(cellBounds(10, 8, const Rectangle(20, 20, 2, 2)).width, 0);
    final List<Rectangle<int>> regions = cellRegions(19, 10, size: 8).toList();
    expect(regions, hasLength(6));
    expect(regions.fold<int>(0, (n, r) => n + r.width * r.height), 190);
    expect(regions.last, const Rectangle(16, 8, 3, 2));
    expect(() => cellRegions(4, 4, size: 0).toList(), throwsRangeError);
  });

  testWidgets('Frame slices run within a budget and can be cancelled', (tester) async {
    var ran = 0;
    Iterable<void> steps(int n) sync* {
      for (var i = 0; i < n; i++) {
        ran++;
        yield null;
      }
    }

    final whole = FrameSlices(steps(5));
    expect(whole.advance(), isTrue);
    expect((ran, whole.done), (5, true));
    ran = 0;
    final sliced = FrameSlices(steps(5));
    expect(sliced.advance(budget: Duration.zero), isFalse);
    expect(ran, 1);
    var frames = 0;
    final Future<bool> cancelled = FrameSlices(steps(100)).run(budget: Duration.zero, cancelled: () => ++frames >= 3);
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(await cancelled, isFalse);
    expect(frames, 3);
    expect(const Size(64, 48).unit, 2);
  });

  testWidgets('A kept mesh draws like the batch, and lanes keep their detail', (tester) async {
    await tester.runAsync(() async {
      void fill(RectBatch batch) => batch
        ..add(0, 0, 8, 8, 0xffff0000)
        ..add(4, 4, 8, 8, 0x8000ff00);
      final Uint8List drawn = await paintPixels(const Size(16, 16), (c) {
        final batch = RectBatch();
        fill(batch);
        batch.draw(c);
      });
      final batch = RectBatch();
      fill(batch);
      final Vertices mesh = batch.build()!;
      final Uint8List kept = await paintPixels(const Size(16, 16), (c) => RectBatch.drawMesh(c, mesh));
      expect(kept, drawn);
      mesh.dispose();
      expect(RectBatch().build(), isNull);

      const painter = LanePainter();
      final Path route = painter.path(const [
        [(1, 1), (1, 4), (5, 4)],
      ]);
      Future<Uint8List> lane(LaneStyle style, {int seed = 0}) => paintPixels(const Size(224, 192), (c) => painter.paintPath(c, route, style, seed: seed));
      final Uint8List dirt = await lane(LaneStyle.dirt);
      expect(await lane(LaneStyle.dirt), dirt);
      expect(await lane(LaneStyle.dirt, seed: 3), isNot(dirt));
      final Uint8List paved = await lane(LaneStyle.paved);
      expect(paved, isNot(dirt));
      expect(await lane(LaneStyle.paved), paved);
    });
  });
}
