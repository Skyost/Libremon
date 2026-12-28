# Tools

## Map audit

`MapAudit` reviews a set of maps without playing them. It assumes every traversal ability,
such as crossing water. Run it in a test so a broken map fails the build.

```dart
final issues = MapAudit<String>(
  {'town': townCollision, 'route': routeCollision},
  links: links,
  portals: {
    'town': [(cell: const Cell(4, 6), to: 'shop', exit: const Cell(3, 7))],
  },
  objects: {
    'town': {const Cell(8, 3): 'sign', const Cell(12, 9): 'item'},
  },
  entries: {'town': [const Cell(5, 5)]},
).run();

expect(issues.where((i) => i.error), isEmpty);
```

| Code | Meaning |
| --- | --- |
| `duplicate` | Two portals on the same cell. |
| `destination` | A portal leads to a missing map or cell. |
| `arrival` | The arrival cell of a portal is blocked. |
| `dead-end` | No way out after arriving. |
| `seam` | A seam is invalid, or one side is open while the other is blocked. |
| `level` | The two sides of a seam are at different heights. |
| `cut` | No passage at all along a seam. |
| `coordinates` | An object lies outside its map. |
| `overlap` | Two objects share a cell. |
| `unreachable` | A portal cannot be reached from any entry. |
| `inaccessible` | An object cannot be reached or faced. |

Errors break the game. Other issues deserve a look. `landing` overrides `defaultArrival`
when your doors place the player differently, and `canStop` tells where the player can stop
after the audit.

### Puzzles that change the map

Use `MapAudit.reachable` for fixed collision. For moving obstacles, `MapAudit.solve` searches states in order of action count. Include everything that changes future moves in an immutable value with structural equality. One example is a player who must first walk left to open the exit on the right.

```dart
(int, bool)? step((int, bool) state, int action) {
  final x = state.$1 + action;
  if (x < 0 || x > 2 || x == 2 && !state.$2) return null;
  return (x, state.$2 || x == 0);
}

final route = MapAudit.solve<(int, bool), int>(
  [(1, false)],
  goal: (s) => s.$1 == 2,
  actions: (_) => [-1, 1],
  move: step,
  limit: 32,
);
assert(route != null && route.verify(step));
```

A route includes the starting state, all actions and each resulting state. A null result means the search exhausted the reachable states. Exceeding `limit` throws `StateError` and leaves the question open. Feed the same transition rules to the player and the audit. For crates, include the full arrangement and any persistent switch positions.

## Debug inspector

`FieldInspector` is an overlay for debugging maps. F1 shows collision, F2 levels and links,
F3 the bounds of everything recorded this frame, and F4 a grid with coordinates.

```dart
final inspector = FieldInspector();

// In onKeyEvent:
if (inspector.handle(event)) return KeyEventResult.handled;

// While rendering:
inspector.begin();
inspector.record('keeper', keeperRectOnScreen, depth: keeper.y.toDouble());

// Last, above everything:
inspector.draw(canvas, collision, origin: mapOriginOnScreen, cellSize: tile * zoom);
```

`inspect(point)` lists what is drawn under a point, topmost first, for a hover tooltip.

## Debug commands

`DebugCommands` exposes only registered handlers. `DebugCommand.syntax`
validates argument count. Check ranges and permissions before changing state.
Use `blocked` to recheck availability on every command and `?` for help.
The host owns pause, focus, release-build gating and save policy.

## Offline map review

[`ReviewAtlas`](review_atlas.md) places maps using `MapLinks` and plans matched views
from both sides of each seam. The offline viewer adds zoom, portals, collision overlays,
comparison between builds and annotations.

## Contact sheets

`ContactSheet` lays out many pictures on numbered pages with captions, to
review every map of a game at a glance. It returns PNG bytes and the rows of a
CSV index, which `toCsv` formats, so a tool stores them anywhere.

```dart
const sheet = ContactSheet(columns: 4, rows: 4);
final pages = await sheet.build(mapNames, (name) async {
  final renderer = await TiledRenderer.load(fields[name]!, loadImage);
  final image = await renderToImage(renderer.size, (canvas, _) {
    canvas.drawImage(renderer.below, Offset.zero, Paint());
    canvas.drawImage(renderer.above, Offset.zero, Paint());
  });
  final issues = audit.issues.where((i) => i.map == name);
  return (caption: name, image: image, columns: [issues.length]);
});
for (final page in pages) {
  File('maps-${page.number}.png').writeAsBytesSync(page.png);
}
File('maps.csv').writeAsStringSync(toCsv(['page', 'cell', 'map', 'issues'], pages.expand((p) => p.rows)));
```

## Shader probe

`ShaderProbe` renders scenes at fixed times, so the same scene always gives
the same picture. A change to a shader then shows up as a changed file, and
`imageDifference` measures it for a regression test. Shaders need a real GPU,
so run the probe as an app, not under `flutter test`. Write a small entry point that calls
`WidgetsFlutterBinding.ensureInitialized()`, renders your cases to PNG files and exits.

## Frame probe

`FrameProbe` tells whether a game runs smoothly and why not. It records the
timing of every frame, counts the frames the display had to show twice, and
lists the slow ones with the marks you made around them. Use a profile or
release build: debug timings are not representative.

```dart
final probe = FrameProbe()..start();
scene.onEnterMap = (map) => probe.mark('enter $map');
await runAcross(game); // scripted input, such as holding a direction
final report = await probe.stop();
print(report);
// 1499 frames at 16.67 ms, 2 dropped
// build   p50 1.98  p95 3.93  p99 5.21  max 18.30 ms
// raster  p50 0.87  p95 3.95  p99 12.66  max 24.43 ms
//   slow frame: build 18.3 ms, raster 1.4 ms, 1 dropped before • enter route38
```

Mark what may cost time in a frame, such as baking a map or rebuilding a
texture, to see which of them line up with the slow frames.

## Test helpers

`package:libremon/testing.dart` helps widget and integration tests play a game. It only
depends on Flutter.

```dart
import 'package:libremon/testing.dart';

await waitUntil(() => game.loaded, (step) => tester.pump(step));

await walkRoute(parseRoute('3R 2U L'), (direction) async {
  await tester.sendKeyEvent(keys[direction]!);
  await waitUntil(() => game.idle, tester.pump);
}, facing: () => game.facing);

final png = await captureBoundary(sceneKey); // compare or save a screenshot
```

`walkRoute` presses twice when the character must turn first, as with `DirectionBuffer`.

`paintPixels` draws on a transparent canvas and returns its RGBA bytes, and
`countPixels` counts those that match, to test procedural art:

```dart
final pixels = await paintPixels(const Size(96, 64), (c) => dressing.stairs(c, 20, 10, 48, 3));
expect(countPixels(pixels, (r, g, b, a) => a > 0), greaterThan(0));
```

## Measuring performance

[The benchmark](../tool/benchmark.dart) exercises route registration, simultaneous movement,
pathfinding with and without reservations, and battle journals. Compile once, then compare
the median of seven timed rounds on the same machine after two warm-up rounds.

```sh
dart compile exe tool/benchmark.dart -o /tmp/libremon-benchmark
/tmp/libremon-benchmark
```

These CPU timings exclude rendering. To measure a scene, record Flutter frame timings in
a profile or release build with the same viewport, weather, camera and render scale.
