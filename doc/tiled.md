# Tiled maps

libremon reads maps made with the [Tiled](https://www.mapeditor.org) editor through the
[tiled](https://pub.dev/packages/tiled) package.

## Loading

```dart
final field = await TiledField.load(
  await rootBundle.loadString('assets/maps/town.tmx'),
  (path) => rootBundle.loadString('assets/maps/$path'), // external tilesets, templates
);

final collision = FieldCollision(field.map);
```

Orthogonal maps support square and rectangular tiles. Use `field.metrics.width` and
`field.metrics.height` for the two axes. The legacy `field.tileSize` returns the width.
`field.metrics.cellAt(x, y)` converts a world point to a cell. `field.metrics.foot(cell)`
uses a bottom inset of 3/32 of the cell height unless you provide an inset in pixels.
Pass `metrics: field.metrics` to `CellBox.foot` and `FieldShape.at` for consistent contacts
and blocking cells. `TiledRenderer.cellSize` returns a Flutter `Size` before camera zoom.

## Conventions

All conventions are optional. Use the ones you need.

| In Tiled | Becomes |
| --- | --- |
| Tile property `surface` (`floor`, `wall`, `water`, `ice` or `pit`) | The `Surface` of the cell. The topmost tile layer that defines one wins. Other cells use `fallback`. |
| Tile layer named `collision` | Walls wherever it has a tile, unless that tile has its own `surface`. It is never drawn. |
| Tile property `level` (int) | The elevation of the cell, including on the collision layer. |
| Map property `spatial` (string) | A JSON `FieldGrid` with optional `levels`, `links` and `passages` in cell coordinates. An explicit level overrides the tile's level. |
| Object of class `portal`, with properties `to` (string), `exitX` and `exitY` (int) | An entry of `field.portals`, ready for the [map audit](tools.md#map-audit). |
| Any other object | An entry of `field.objects`, by cell, with its name. |
| Tile layer property `above` (bool) | Drawn over the characters by `TiledRenderer`. |

Your own properties are available too:

```dart
final grass = field.cellsWith('kind', 'grass');
final music = field.tiled.properties.getValue<String>('music');
final spawns = field.objectsOf('spawn').map(field.cellOf);
final kind = field.propertyAt<String>(cell, 'kind');
```

## Rendering

`TiledRenderer` composes the ground into `below` and any visible foreground into
`above`. Check `hasAbove` before requesting the foreground to avoid allocating a
transparent layer on maps without one. Composing the layers once keeps tiles aligned
during camera motion. Flipped and rotated tiles and taller tiles such as
trees are supported. Animated tiles are drawn from their first frame.

```dart
final tiles = await TiledRenderer.load(field, (source) => images.load('maps/$source'));

// In render:
canvas.drawImage(tiles.below, Offset.zero, pixelPaint);
scene.draw(); // characters and scenery
if (tiles.hasAbove) canvas.drawImage(tiles.above, Offset.zero, pixelPaint);
```

`TiledCache` keeps the renderers of the last visited maps and disposes the oldest ones.
Use `TiledCache<String>(capacity: 6, maxBytes: 128 * 1024 * 1024)` to also cap estimated layer
memory. Each map reserves one RGBA image per required layer at its native resolution. Shared source atlases are
excluded. The last foreground map can exceed the budget alone. Check `cache.textureBytes` for
the current estimate.

For custom map renderers, `TileRecording` pauses at iterator checkpoints. Place
checkpoints on visited cells so sparse areas respect the same budget as dense ones.
Use `tileWindow` to select the blocks intersecting the camera with a guard band.
The default 512-pixel blocks span 16 tiles at 32 pixels per tile. Retain the source
picture while moving the window. `rasterizeBlocks` reuses the overlap from the
previous image and keeps vector paths in block-local coordinates. Pass only a
previous image from the same recording and dispose it after the call. For simple
raster content, `rasterizeWindow` draws a single crop.

Rasterising a block from a single recording replays every operation of the
map. On a large map, record it in blocks instead: `TileRecording.blocks` draws
on a `BlockCanvas`, which sends each operation to the blocks it touches. Your
drawing code does not change. Moving the window then replays only the new
blocks: on a 4096 pixel map, sliding a 1536 pixel window by one block took
0.3 ms instead of 10 ms, and recording took about half as long again, spread
over frames as before.

```dart
final recording = TileRecording.blocks(Size(map.width * 32.0, map.height * 32.0), drawMap);
await recording.run();
final blocks = recording.finishBlocks();

// When the camera leaves the window:
final next = tileWindow(blocks.size, view, current: region);
if (next != region) {
  final image = blocks.rasterize(next, previous: (texture, region));
  texture.dispose();
  (texture, region) = (image, next);
}
```

Windows aligned on blocks, as `tileWindow` chooses, have exactly the pixels
`rasterizeBlocks` gives. Dispose the `TileBlocks` when the map leaves the cache.

After entering a map, call `preload` once with neighbours ordered by priority.
The cache protects the current map and every map given to `pin`, such as all
those in view, and reserves space for the candidates in order, so two large
neighbours never evict each other in a loop. Each map is composed over several
frames, within `budget` per frame (1.5 ms by default), and is only published
once complete. A new request or `clear()` cancels outstanding work. The game
retains ownership of shared tileset images.

```dart
cache[mapId] = tiles;
final (:visible, :ahead) = vistas.preloadOrder(view, facing: player.facing);
cache.pin(visible);
await cache.preload(mapId, [...visible, ...ahead], loadRenderer);
```

The same budget is available on a single renderer. `warm` composes the missing
layers across frames, and `bake` gives you the steps: `run` them, or call
`advance` from your own scheduler.
Reading `below` or `above` before the end finishes the bake at once, so a fast
crossing never shows a blank map.

```dart
await tiles.warm(budget: const Duration(milliseconds: 2));

final bake = tiles.bake(above: false);
if (await bake.run(budget: const Duration(microseconds: 800))) {
  bake.publish();
}
```

Combine the map with [`terrainProperties`](rendering.md#surface-maps) to give materials to the
lighting, using your own tile properties:

```dart
final materials = terrainProperties(field.width, field.height, (p) =>
    switch (field.propertyAt<String>(p, 'kind')) {
      'grass' => SurfaceKind.grass,
      'roof' => SurfaceKind.roof,
      _ => SurfaceKind.earth,
    });
```

## Preparing the next maps

Use `TilePreloadPlan` with global map bounds, the camera view, a margin and a heading offset in pixels. `TiledCache.preloadView` pins overlapping maps and warms offscreen neighbours towards the direction of travel. Custom renderers can use `reserve` with a byte estimate and `missing` with their own ordered layers. This lets colour and normal maps follow the same policy as ground and foreground layers.

List every way out of the map, not only the neighbours drawn across the edges: otherwise
a crossing bakes the next map during a frame, which shows as a hitch, most of all when
running. `MapLinks.neighbourBounds` gives every map joined by a seam, in cells, and
`warps` takes doors and warps, each with the cell to step on and the part of the
destination to prepare. Keep planning inside buildings too. `TilePreloadPlan.leadFor`
turns a speed into a margin and a heading long enough to finish baking first:

```dart
final lead = TilePreloadPlan.leadFor(running ? 286 : 168); // map pixels per second
final plan = TilePreloadPlan(here, [
  for (final (map, cells) in links.neighbourBounds(here))
    (map, Rect.fromLTWH(cells.left * 32.0, cells.top * 32.0, cells.width * 32.0, cells.height * 32.0)),
], view: view, margin: max(256, lead * 1.5), heading: Offset(facing.x * lead, facing.y * lead), warps: [
  for (final door in doors) (door.to, door.cellRect, door.arrivalRect),
]);
```
