# Rendering

This guide covers optional Flutter canvas helpers. For a 3D renderer, start with the
[ground and footprint rules](field.md#ground-and-footprints). The host can turn the same
samples into vertices and supply its own camera, depth buffer and lighting.

## LightingPass

`LightingPass` is a Flutter canvas post-process for the field. It renders day and night, up to ten
point lights, cloud shadows, materials and relief, contact shadows, depth of field, mist, sun
shafts, bloom, colour grading, vignette, a fade to black and screen distortion around a strike.

```dart
final ambience = Ambience()..hour = 19;
final effects = EffectShaders();
late final lighting = LightingPass(ambience, effects: effects); // effects enables the bloom

Future<void> load() async {
  await Future.wait([effects.load(), lighting.onLoad()]);
}

void paintFrame(Canvas canvas, Size viewport, double ratio, double dt) {
  lighting.update(dt);
  lighting.render(canvas, viewport, paintWorld, pixelRatio: ratio);
}
```

The host supplies a synchronous `void paintWorld(Canvas canvas)` callback. The pass scales the target for the view density. A frozen frame can skip the callback entirely. Advance game state before painting.

Every input is given while the scene renders, in screen coordinates (logical pixels). Lights
and layers are cleared after each frame.

| Property | Use |
| --- | --- |
| `lights` | Point lights, see below. |
| `focus` | Centre of the vignette and of the fade, usually the player. |
| `outside` | Day and night apply outdoors. Indoors, `indoorDaylight` or `roomDay` set the level. |
| `fade` | 0 shows the scene, 1 hides it. |
| `biome` | Ambient effects of the place, see below. |
| `mist`, `heat` | Extra fog and a heat haze over the distance. |
| `worldOrigin`, `projection` | Screen position of the world origin and size of one world pixel, so clouds and mist stick to the ground. |
| `impact`, `impactStrength`, `impactMotif` | Screen distortion around a strike, shaped by an `EnergyMotif`. |

Ground stays wet for 32 seconds after rain stops (`wetness()`).

The pass defaults to full display density. Set `ambience.renderScale` between
`.5` and `1` to change the resolution of the final lighting pass. At `.75`
it shades about 56% as many pixels, at the cost of a softer field. Keep
the HUD outside that pass so text stays sharp. Both `GameSettings` and
`Ambience.toJson()` save the choice.

Set `ambience.autoRenderScale = true` to let `LightingPass` adjust its scale from
Flutter raster timings. It checks groups of 60 frames against a 60 Hz target and
requires three comfortable groups before raising quality. Read `lighting.lightingScale`
for the current value. Switching automatic mode off restores the manual preference.
Timing changes leave saved settings untouched.

For a menu that covers the field, set `lighting.frozen = true` to keep one
lit frame until play resumes. Set it back to `false` on closing the menu.
The cached frame follows size, screen density and render scale changes.
Call `lighting.invalidate()` when other settings or scenery change during
the freeze. Keep the pass live for cutscenes and damage animations.
Call `lighting.dispose()` and `effects.dispose()` when closing the game.

## Visible scenery

`FieldIndex` groups static anchors into buckets. Its results keep the original
paint order. Use the same coordinates for the anchors and camera rectangle,
and include the overhang of the tallest sprite. Rebuild the index when the
layout changes.

```dart
final trees = FieldIndex<Tree>(forest, (tree) => tree.foot);
for (final tree in trees.visible(view.inflate(128))) {
  tree.paint(canvas);
}
```

## Lights

```dart
lighting.lights.add(Light(lampOnScreen, 150 * zoom, .9,
    color: const Color(0xffffcd79), pulse: Pulse.steady, emission: 1));
```

`power` is the intensity, `pulse` makes it `steady`, flicker like a `candle` or `flash`, and `emission`
controls how much the source itself glows in the bloom. When more than ten lights are
registered, `visibleLights` keeps the strongest ones near the focus.

## Depth

Register sprites with `depth` (or `depthRect` for shapes). The mask keeps characters sharp
and protects them from the distortion, and places scenery in depth for the depth of field.

```dart
lighting.depth(sheet, frameSource, frameOnScreen, frameOnScreen.bottom / screenHeight,
    sharp: true);
```

## Relief

`ground(normalMap, rect)` gives a normal map for the terrain drawn at `rect`. Several calls
are merged into one image.

## Surface maps

`lighting.maps` is a `SurfaceMaps` recorded every frame. It tells the shader how surfaces react
to light:

- `terrain(image, rect)` draws a material map baked once with `terrainProperties`.
- `stamp(kind, sprite, src, dst)` marks the opaque pixels of a sprite, and `stampFacade` a
  building with its roof.
- `contact(rect)` adds a soft contact shadow under an object.
- `emit(rect, color, strength)` adds a bloom source, such as a lit window.

```dart
final materials = terrainProperties(map.width, map.height, (p) => switch (map.at(p)) {
  Surface.wall => SurfaceKind.stone,
  Surface.water => SurfaceKind.water,
  Surface.ice => SurfaceKind.ice,
  _ => SurfaceKind.grass,
}, lip: (p) => map.at(p) == Surface.wall);

// Each frame:
lighting.maps.terrain(materials, mapRectOnScreen);
lighting.maps.contact(shadowRectOnScreen);
```

`SurfaceKind` values: `neutral`, `grass`, `stone`, `wood`, `metal`, `roof`, `water`, `ice`
and `earth`. Their roughness drives highlights, rain streaks and reflections.

## Biomes

| Biome | Effect |
| --- | --- |
| `plain` | None. |
| `forest` | Dappled shade from a canopy. |
| `goldenDust` | Floating golden motes and shafts of light. |
| `embers` | Falling ash and flickering embers. |
| `coast` | Foam on the water. |
| `frost` | Glints on ice. |
| `ruins` | Glowing inlays and a faint shimmer. |
| `alpine` | Snow on the ground. |

## Visual settings

`Ambience.effects` toggles each layer: `bloom`, `depth`, `grade`, `vignette`, `diffuse`,
`shadows`, `rays`, `normals`, `wind`, `particles`, `fog`, `dust`, `fireflies`, `leaves`,
`reflection` and `distortion`. `exposure` and `contrast` adjust the final image. Expose them
in your settings menu for slower devices.

## Water bodies

`WaterBodies` merges the water cells of a map into one shape. The animated
surface is drawn once for the whole view, clipped to that shape, so ripples
never break at tile edges. With `roundness`, the outer corners of the shore
are rounded.

```dart
final water = WaterBodies(map.width, map.height, (p) => map.at(p) == Surface.water, roundness: .3);

water.paint(canvas, effects, time: clock, view: view, daylight: ambience.day);
water.paintFoam(canvas, time: clock, view: view,
    foam: (land) => map.at(land) == Surface.wall ? null : const Color(0xccdff6ff));
final mirrors = water.rows(view); // clip reflections to these
```

`shore` lists each water cell with the sides that touch land, to stamp your
own bank tiles. Row runs and bank edges are cached after the first query.
Create a new `WaterBodies` when the layout changes, for example at low tide. `banksAt` queries one cell. Pass `includeBoundary: true`
when a neighbouring map supplies the land on the other side.
`contour(bevel: .25, hardBank: isPier)` traces a closed mask and an open
foam line in map pixels. Both paths share the same corners. The foam
stops at map seams and wherever `isPier` returns true.

## Coastlines and shallows

`Coastline` turns that contour into a shore: the same outline gives the bank
painted into the ground, the clip of the animated water and the foam, so the
three always meet. `CoastStyle.beach`, `meadow` and `rock` are starting
points; each band is a stroke centred on the shore line.

```dart
final coast = Coastline.of(water, bevel: .25, hardBank: isQuay);
final shallows = Shallows(water, coast: coast, quay: isQuay, stony: (land) => .3);

// Once, into the baked ground, or every frame:
coast.paintBank(canvas, CoastStyle.beach);
// Every frame:
water.paint(canvas, effects, time: clock, view: view, clip: coast.water);
canvas
  ..save()
  ..clipPath(coast.water);
shallows.paint(canvas, ShallowStyle.sea);
canvas.restore();
coast.paintFoam(canvas, CoastStyle.beach, time: clock);
```

`Coastline.of` only traces the outline. The spray, flecks and froth are
sampled along it on first use, and only those the style asks for.

`Coastline.polygon` builds a shore from your own points, in map pixels, with
each turn cut by a few pixels, for a bank that does not follow cell edges.
With `open: true`, only the line from the first to the last point is a shore,
and `closing` points close the water mask without a bank, for example along
the map edge. `Shallows` adds a light shelf along the banks, pebbles below the
surface and the shade of quays; `quays` lists the water cells beside a quay.

## Rock relief

`RockRelief` paints irregular strata over cliffs and cave walls, following the
rock cells. Above a ledge, the strata recede into the rock behind it, and the
toe stays inside its cell, so a ladder or an opening keeps its footprint.
Side walls get angled outcrops and drops get a lip. Paint it once into the
baked map: it is made of many small polygons.

```dart
final relief = RockRelief(map.width, map.height,
    rock: (p) => map.at(p) == Surface.wall,
    open: (p) => map.walkable(p) || map.at(p) == Surface.water,
    reserved: (p) => ladders.contains(p),
    seed: mapIndex);
relief.paint(bakedCanvas, RockPalette.granite, cold: false);
```

`ledges()` lists the runs of rock with open ground just below them.

`paint` and `paintFloor` take a `region`, in cells, so a large map can be baked
over several frames, as `TiledBake` does for tiles. The result is the same as a
single pass: every cell draws its own pseudo-random detail, and a ledge is
painted with the region that holds its first cell.

`FrameSlices` spreads such work over frames within a time budget. Write it as a
generator that yields between steps, and `cellRegions` cuts the map:

```dart
Iterable<void> bake(Canvas canvas) sync* {
  for (final region in cellRegions(map.width, map.height, size: 8)) {
    relief.paintFloor(canvas, palette, floor: map.walkable, region: region);
    relief.paint(canvas, palette, region: region);
    yield null;
  }
}

await FrameSlices(bake(canvas)).run(budget: const Duration(milliseconds: 2));
```

`TiledRenderer.warm` uses the same scheduler. For your own detail, draw from
`cellHash(x, y, seed)` rather than a shared `Random`, so the result does not
depend on the order the cells are painted in.

`paintFloor` covers the open ground with gravel in the palette's `soil`, darker
along walls and wet along water, with optional crystal `veins`. `RockPalette` has
seventeen palettes, from `granite`, `limestone` and `chalk` to `volcanic`,
`glacier` and `amethyst`; `RockPalette.all` lists them by name.

```dart
relief.paintFloor(bakedCanvas, RockPalette.volcanic,
    floor: map.walkable, water: (p) => map.at(p) == Surface.water, veins: true);
```

## Ground dressing

`GroundDressing` paints set pieces into the baked ground, in map pixels:

- `decks` lays planks over every deck cell, across the longer span, as on piers
  and bridges. Sides over water get a beam and a post every other cell; sides
  onto land stay open. `TimberStyle.oak`, `cedar` and `driftwood` are provided.
- `steppingStones` places flat stones at the given centres.
- `stairs` draws a flight of steps, each one wider than the last, with cheeks.

```dart
final dressing = GroundDressing();
dressing.decks(canvas, Rectangle(0, 0, map.width, map.height), piers.contains,
    TimberStyle.oak, water: (p) => map.at(p) == Surface.water);
dressing.steppingStones(canvas, [Offset(304, 980), Offset(310, 1002)]);
```

`SnowCover` lays a smooth field of snow over the whole map, with no seams between
tiles. `SnowCover.drift` makes it thick along one side and thin away from it,
with an irregular edge; or pass your own `depth(x, y)`.

```dart
final snow = SnowCover.drift(map.width, map.height, side: Facing.up, start: 3, end: 12);
snow.paint(canvas, opacity: .8);
```

The snow mesh is built on the first `paint` and kept while the opacity stays
the same, so painting it every frame costs a single draw. Call `dispose` when
leaving the map.

`Cascade` is a small animated waterfall with rocks on either side and foam
where it lands. Paint it every frame; `bounds` tells when it is in view.

```dart
const fall = Cascade(Offset(144, 102), drop: 40, narrow: true);
if (fall.bounds.overlaps(view)) fall.paint(canvas, clock);
```

Like the rest of the dressing, it is drawn for 32 pixel cells and scaled to
`tileSize`.

## Batched rectangles

Pixel-art detail is often hundreds of small rectangles. Recording each one costs
more than drawing it, so `RectBatch` writes them to typed arrays and sends one
mesh. Rectangles keep their order and are not anti-aliased. `paintFloor`,
`decks`, `WaterBodies.paintFoam` and `CaveAtmosphere` use it; use it for your
own detail too.

```dart
final batch = RectBatch();
for (final fleck in flecks) {
  batch.add(fleck.x, fleck.y, 2, 1, fadeArgb(0xfff0cc80, fleck.alpha));
}
batch.draw(canvas); // one call, and the batch is empty again
```

For detail that never changes, `build` returns the mesh to keep and draw with
`RectBatch.drawMesh` every frame. `LanePainter` keeps the speckles and joints of
a route this way, with the `Path`, as long as the style, width and seed stay the
same: reuse the same route object rather than building it again each frame.

## Shadows

`SpriteShadows` casts the shadows of characters and props:

- `castShadow` projects the sprite's silhouette away from the sun, longer in
  the morning and evening, and gone at night;
- `lampShadow` casts it away from a nearby `Light` at night, fading with
  distance;
- `shade` darkens a soft ellipse under feet and objects.

With `maps`, `shade` records the ground contact for the lighting pass.
Use `SpriteShadows.fromSun` to share the projection with buildings. For a
raised lamp, pass the ground position of the pole as the shadow origin.

```dart
final shadows = SpriteShadows(hour: ambience.hour, daylight: ambience.day, maps: lighting.maps);
shadows.castShadow(canvas, sheet, frame, foot, const Size(32, 32));
for (final lamp in nearbyLamps) {
  shadows.lampShadow(canvas, sheet, frame, foot, const Size(32, 32), lamp);
}
```

## Interior lights

`InteriorLight` adds ceiling fixtures, candles and rows of lamps to the
lights of the `LightingPass`, skipping those off screen and keeping within
ten lights. `InteriorLight.shaft` paints a shaft falling from a high window.

```dart
final room = InteriorLight(lighting.lights, Offset.zero & screenSize);
room.row(screen(64, 40), screen(448, 40), 96, 120, .8, const Color(0xffffe0a0));
room.fixture(screen(256, 300), 90, 1, const Color(0xffff9a50), flame: true);
InteriorLight.shaft(canvas, screen(120, 0), 200, 60, const Color(0x30fff2d0), drift: -40);
```

## Windows

- `paintWindowFromInside` paints the sky seen through the panes of a room: dark at night,
  orange at dusk, grey in the rain, white in the mist, with falling snow or leaves and the glass
  shader.
- `paintSunShaft`, `sunDrift` and `daylightColor` add shafts of light swinging with the hour.
- `paintLitWindow` makes a window glow warm at night, seen from outside, and returns the light
  it spills onto the ground.

```dart
final spill = paintLitWindow(canvas, glassRect, ambience, time: clock, seed: index.toDouble(),
    maps: lighting.maps);
if (spill != null) lighting.lights.add(spill); // convert to screen coordinates if needed
```

## Parallax backdrops

`ParallaxBackdrop` draws a battle backdrop from planes, back to front. Still planes are
rasterised once, so detailed pixel art costs one image per frame, then shifted by their
parallax factor. Live planes are painted every frame.

```dart
final backdrop = ParallaxBackdrop(artHeight: 240);
final layers = [
  BackdropLayer.still('sky', .3, paintSky),         // (canvas, widthInArtPixels)
  BackdropLayer.still('hills', .8, paintHills),
  BackdropLayer.live('water', paintWater),           // (canvas, size, pan)
  BackdropLayer.live('fighters', paintFighters),
];

backdrop.draw(canvas, size, layers, key: place, pan: cameraPan);
```

The cache is rebuilt when `key` or the screen width changes.

### Battle sets and formations

`BattleSet` describes the scenery of one kind of battle: the planes behind the
combatants, those in front of them (overhanging leaves, falling snow), and tags
for the ground and water, of a type you choose. `BattleFormation` places the
combatants, one or several per side, as fractions of the view.

```dart
final forest = BattleSet<Ground>(
  behind: [BackdropLayer.still('sky', .48, paintSky), BackdropLayer.still('trees', 1.4, paintTrees)],
  front: [BackdropLayer.live('leaves', paintLeaves)],
  floor: Ground.grass,
);
const formation = BattleFormation();

forest.draw(canvas, size, backdrop, key: place, pan: pan, fighters: (canvas, size, pan) {
  for (final c in formation.order(size, players: 2, opponents: 2)) {
    paintCombatant(canvas, c.player, c.slot, c.foot, formation.scale(player: c.player, slot: c.slot));
  }
});
```

`order` lists the feet back to front: the opponents, then the player's side,
each starting with the partner that stands further back.

## Your own shaders

`ShaderPasses<K>` loads a set of fragment shaders, sets the rect uniforms and draws them:

```dart
final passes = ShaderPasses<MyPass>({MyPass.glow: 'shaders/glow.frag'});
await passes.load();
passes.draw(canvas, MyPass.glow, rect, [time, strength]);
```
