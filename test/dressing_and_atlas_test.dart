import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon/testing.dart';

int _opaque(Uint8List bytes) => countPixels(bytes, (r, g, b, a) => a > 0);

int _alphaAt(List<int> bytes, int width, int x, int y) => bytes[(y * width + x) * 4 + 3];

typedef _Place = ({String name, int x, int y});

void main() {
  group('Ground dressing', () {
    testWidgets('Decks fill their cells and put beams only over water', (tester) async {
      await tester.runAsync(() async {
        // A pier going down into water, from land on the top row.
        bool deck(Cell p) => p.x == 1 && p.y >= 1 && p.y <= 2;
        bool water(Cell p) => p.y >= 1 && !deck(p);
        final dressing = GroundDressing();
        final Uint8List px = await paintPixels(const Size(96, 128), (c) => dressing.decks(c, const Rectangle(0, 0, 3, 4), deck, TimberStyle.oak, water: water));
        expect(_alphaAt(px, 96, 48, 48), 255);
        expect(_alphaAt(px, 96, 10, 10), 0);
        // A post caps the left beam on the even row.
        expect(_alphaAt(px, 96, 34, 70), 255);
        expect(_opaque(px), greaterThanOrEqualTo(32 * 64));
      });
    });

    testWidgets('Snow drifts thin out away from their side', (tester) async {
      await tester.runAsync(() async {
        final snow = SnowCover.drift(4, 4, side: Facing.down, start: 1, end: 3, roughness: 0);
        expect(snow.depth(2, 4), 1);
        expect(snow.depth(2, 0), 0);
        final Uint8List px = await paintPixels(const Size(128, 128), (c) => snow.paint(c, opacity: 1));
        expect(_alphaAt(px, 128, 64, 124), greaterThan(200));
        expect(_alphaAt(px, 128, 64, 4), lessThan(10));
      });
    });

    testWidgets('Stones, stairs and cascades paint within their bounds', (tester) async {
      await tester.runAsync(() async {
        final dressing = GroundDressing();
        final Uint8List stones = await paintPixels(const Size(96, 64), (c) => dressing.steppingStones(c, const [Offset(24, 32), Offset(72, 32)]));
        expect(_alphaAt(stones, 96, 24, 32), 255);
        final Uint8List steps = await paintPixels(const Size(96, 64), (c) => dressing.stairs(c, 20, 10, 48, 3));
        expect(_alphaAt(steps, 96, 40, 25), 255);
        expect(_alphaAt(steps, 96, 40, 50), 0);
        const fall = Cascade(Offset(48, 100));
        final Rect b = fall.bounds;
        expect(b.contains(const Offset(48, 40)), isTrue);
        final Uint8List water = await paintPixels(const Size(96, 120), (c) => fall.paint(c, 1.5));
        expect(_alphaAt(water, 96, 48, 60), 255);
      });
    });
  });

  testWidgets('Every palette gives a gravel floor with edges along walls', (tester) async {
    await tester.runAsync(() async {
      final FieldMap map = FieldMap.parse(['###', '...', '...'], {'.': Surface.floor, '#': Surface.wall});
      for (final RockPalette palette in RockPalette.all.values) {
        final relief = RockRelief(3, 3, rock: (p) => map.at(p) == Surface.wall, open: map.walkable);
        final Uint8List px = await paintPixels(const Size(96, 96), (c) => relief.paintFloor(c, palette, floor: map.walkable, veins: true));
        expect(_alphaAt(px, 96, 48, 80), 255);
        expect(_alphaAt(px, 96, 48, 16), 0);
      }
      expect(RockPalette.all, hasLength(17));
    });
  });

  testWidgets('The location banner slides in, holds, then leaves', (tester) async {
    Widget banner(String place, {bool announce = true}) => Directionality(
      textDirection: TextDirection.ltr,
      child: LocationBanner(
        place: place,
        announce: announce,
        hold: const Duration(seconds: 1),
        child: Text(place),
      ),
    );
    await tester.pumpWidget(banner('Harbour'));
    expect(find.text('Harbour'), findsNothing);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Harbour'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Harbour'), findsNothing);
    await tester.pumpWidget(banner('Woods', announce: false));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('Woods'), findsNothing);
    await tester.pumpWidget(banner('Village'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Village'), findsOneWidget);
    await tester.pumpAndSettle();
  });

  testWidgets('The atlas view moves the selection with keys and taps', (tester) async {
    const places = <_Place>[(name: 'west', x: 1, y: 2), (name: 'east', x: 7, y: 2), (name: 'north', x: 4, y: 0)];
    final atlas = RegionalAtlas<_Place>(
      places,
      center: (p) => Point(p.x + .5, p.y + .5),
      bounds: (p) => Rectangle(p.x, p.y, 1, 1),
      canTravel: (p) => p.name != 'north',
      visible: (_) => true,
    );
    _Place selected = places.first;
    final confirmed = <String>[];
    final flags = <String>{};
    final markers = MapMarkers(flags, count: 2)..[places[1].name] = 1;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: StatefulBuilder(
          builder: (context, setState) => Center(
            child: SizedBox(
              width: 320,
              height: 160,
              child: AtlasView<_Place>(
                atlas: atlas,
                selected: selected,
                here: places.first,
                columns: 8,
                rows: 4,
                roads: const [
                  [Point(1.5, 2.5), Point(7.5, 2.5)],
                ],
                marker: (p) => markers[p.name],
                markerBuilder: (context, symbol) => Text('pin$symbol'),
                onSelect: (p) => setState(() => selected = p),
                onConfirm: (p) => confirmed.add(p.name),
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('pin1'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(selected.name, 'east');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(confirmed, ['east']);
    // The grid of 8 × 4 units fills the 320 × 160 box, 40 pixels per unit.
    final Offset origin = tester.getCenter(find.byType(AtlasView<_Place>)) - const Offset(160, 80);
    await tester.tapAt(origin + const Offset(4.5 * 40, .5 * 40));
    await tester.pump();
    expect(selected.name, 'north');
    await tester.tapAt(origin + const Offset(4.5 * 40, .5 * 40));
    expect(confirmed, ['east', 'north']);
  });
}
