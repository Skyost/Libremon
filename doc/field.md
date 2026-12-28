# Field

## Maps and collision

`FieldMap` stores one `Surface` per cell: `floor`, `wall`, `water`, `ice` or `pit`. Parse it
from text rows and a legend:

```dart
final map = FieldMap.parse(
  ['#######', '#..**.#', '#~~...#', '#######'],
  {'#': Surface.wall, '.': Surface.floor, '~': Surface.water, '*': Surface.ice},
);
```

`FieldCollision` adds what moves or blocks on top of the terrain:

```dart
final collision = FieldCollision(
  map,
  solid: (p) => furniture.contains(p),       // never walkable
  occupied: (p) => characters.any((c) => c.cell == p),
);

final end = collision.destination(cell, Facing.right); // null when blocked
```

- `destination` follows ice slides until something stops the actor, and refuses pits.
- `canEnter(from, to, water: true)` allows surfing.
- `pushTarget` and `slide` move boulders; `clearTransit` checks the cells crossed by a jump.
- `nearest(from, goal, through: ...)` finds a short path for scripted walks.

`cellHash(x, y, seed)` gives a stable pseudo-random value per cell, for
procedural detail that must not change with the drawing order. `cellBounds`
clips a region to the map, and `cellRegions` cuts a map into squares to process
over several frames.

## Finding a path

`GridPathfinder` plans routes on a `FieldCollision`.

- `path` returns the start and one cell per tick. A repeated cell means wait. `search`
  accepts a goal predicate. Both obey the collision grid, ramps, ice and the optional
  avoid set. Set `water: true` for water travel.
- Use `plan(starts, goals)` for a group. Supply only external obstacles to
  `FieldCollision`. Actors without a goal remain parked. Use `CellReservations.reserve`
  to plan around a known route. A cell cannot have two visitors at the same tick
  and actors cannot pass through one another by swapping edges.
- Group planning retries different leaders within a bounded search. A null result
  leaves the party untouched. A different beat order may make a crowded scene possible.

## Levels

`FieldGrid` holds sparse elevation metadata: raised or lowered cells, one-way links such as
ramps and ledges, and covered passages under bridges. `FieldGrid.parse` reads
`{"levels": [[x, y, z]], "links": [[x, y, u, v]], "passages": [[x, y]]}`. Steps between
different levels are refused unless a link allows them. `collision.connects(p, neighbor, q)`
checks a step across a seam into another map. Use `fieldCell` and `groundPoint` to convert
between pixels and cells for any tile size.

## Ground and footprints

The [ground helpers](../lib/src/field/ground.dart) are available through `package:libremon/core.dart`.
They work in map coordinates. A renderer chooses how to project the result onto a screen
or turn it into a mesh.

### Sampling a shared edge

`GroundLattice` reads a `GroundSample` at each cell centre. The sample contains a
height in the units chosen by the game and a 24-bit colour in `0xRRGGBB` format.
Pass half-tile indices to `at(x, y)`. An odd index lies at a centre along that axis,
an even index on a boundary. A centre uses one cell, an edge averages two cells
and a corner averages four. Resolve neighbouring maps in the same coordinate
system so independently built sections agree at their edges.

```dart
import 'package:libremon/core.dart';

GroundSample sample(Cell cell) => cell.x < 0
    ? (height: 0.0, rgb: 0xff0000)
    : (height: 2.0, rgb: 0x0000ff);

void main() {
  final ground = GroundLattice(sample);
  assert(ground.at(0, 0) == (height: 1.0, rgb: 0x800080));
  assert(GroundLattice.cellAt(-1, 1) == const Cell(-1, 0));
}
```

`GroundLattice.cellAt` rounds down, including west and north of the origin.
For a shoreline, call `contourAt(corner, inside)` at each whole-tile corner.
Each returned pair gives the endpoints of a segment as signed half-tile offsets.
Multiply each offset by 0.5 and add the corner to get map coordinates.
Diagonally touching cells produce two separate segments, preserving the gap.

### Fitting an object

Create a `FootprintGrid` with a support predicate derived from the same rules as
navigation. For a house, exclude doors, walkable paths and navigable water.
`fitFront(plot, column)` finds the largest free rectangle inside a `CellBox`
touching its southern edge at that column. It returns `null` when the frontage
cannot fit. The search leaves the grid unchanged.

Call `reserve(owner, box.cells)` to claim the selected rectangle. An empty footprint
or a single unsupported or occupied cell rejects the entire placement. Read
`grid[cell]` to find the owner. Reserve solid supports only. A roof or tree crown
can extend beyond them without changing navigation.

The [ground tests](../test/ground_test.dart) cover sampling, contours and placement.

## Draw order

`FieldLayers` sorts drawing callbacks by their ground contact, with `FieldOrder` breaking ties
(scenery, follower, resident, player). `Occlusion` gives opacity bands to draw a character
partly through a pole, a lantern, a roof edge or foliage. `GroundLight` maps upright sprites
onto the ground as shadows, with one solar direction shared by all objects.

## Autotiling

`terrainMask(cell, joins)` returns one of the 47 blob masks for a cell, given which neighbours
join it. Map the mask to the matching tile of your sheet.

## Seams between maps

Outdoor maps connect along their edges. Declare each seam once; `MapLinks` reads it from both
sides.

```dart
final links = MapLinks<String>(
  {'town': (20, 18), 'route': (12, 40)},
  [(from: 'town', side: Facing.up, low: 4, high: 9, to: 'route', shift: -2)],
);

final next = links.crossing('town', const Cell(5, 0), Facing.up); // ('route', Cell(3, 39))
```

- `shift` offsets the lanes of the other map.
- `neighborOrigin` gives where to paint the neighbouring map in local coordinates.
- `borderPairs` lists facing cells along a seam, used by the [map audit](tools.md).

## Neighbourhoods

`MapNeighborhood` answers read-only queries across the seams of a map, in its local
coordinates. Rendering needs the terrain beyond the edges, to draw the neighbouring maps and
to autotile the border, even where a seam is closed to movement. These queries never trigger
anything, so they are safe while a frame is drawn.

```dart
final near = MapNeighborhood<String, Surface>('town', links,
    terrain: (map, p) => maps[map]!.at(p), outside: Surface.wall);

final (map, local) = near.locate(const Cell(3, -1))!; // ('route', ...)
final mask = near.mask(cell, (t) => t == Surface.water); // autotiling across seams
```

## Vistas beyond the edges

`MapVistas` turns the seams of `MapLinks` into vistas: the neighbouring
maps placed in the grid of the current one, so the world looks continuous
up to the border and beyond. Seams onto the same neighbour at the same
offset share one vista with several openings. Dart-only tools can use
`links.placements(here)` through `core.dart` to get the same origins, sizes
and openings without a canvas.

```dart
final vistas = MapVistas(here, links);

// In map pixels, around the camera:
vistas.paint(canvas, view, (canvas, map, offset) {
  canvas.drawImage(renderers[map]!.below, Offset.zero, Paint());
  paintResidentsAtHome(canvas, map);
}, margin: 96);

// Let the camera look across an opening before the crossing.
final clamped = clampToMap(player);
camera.focus = vistas.follow(clamped, player, view.size);
```

Near an opening, `follow` stops clamping the camera to the current map, so
the next one slides into view. Along a solid border it stays clamped, and
along the seam it keeps to the part both maps share. `Vista.cameraWeight`
gives the weight it uses.

`preloadOrder` tells a [`TiledCache`](tiled.md) what to keep and what to warm
next: the maps in view, to pin, and the neighbours within reach, nearest first
to a point ahead of the player.

```dart
final (:visible, :ahead) = vistas.preloadOrder(view, facing: player.facing);
cache.pin(visible);
cache.preload(here, [...visible, ...ahead], loadRenderer);
```

## Arrivals

`defaultArrival(exit, width, height, free)` places an actor arriving through a door or warp
one step away from the wall or edge it sits against, facing away from it.

## Multi-cell objects

`FieldShape` describes an upright object in map pixels relative to its ground contact: its
size, the base that blocks movement (`baseWidth` × `baseDepth`), its shadow, an optional
carried light and how characters behind it show through (`cover`).

```dart
const lampPost = FieldShape('lamp', 18, 76,
    baseWidth: 10, baseDepth: 5, cover: Cover.lantern, light: (height: 70, radius: 110));

final lamp = lampPost.at(const Point(208, 125));
collisionSolids.addAll(lamp.occupied); // the base only, never the silhouette
```

`CellBox` describes a rectangle of cells, such as a building's footprint, with its `cells`
and its ground contact `foot`.

## Scenery characters show through

`FieldScene` is a depth queue that lets characters show through the scenery in front of
them. Register characters with `actor` and scenery with `scenery` or `object`, then call
`draw`.

```dart
final scene = FieldScene(canvas);
scene.actor(foot.dy, sheet, frameSource, frameRect, order: FieldOrder.player);
scene.scenery(lampFoot.dy, lampRect, paintLamp, cover: Cover.lantern);
scene.draw();
```

When a piece of scenery that is not `Cover.opaque` covers a character drawn before it, the
part of the character that should stay visible is cut out of the scenery, with soft bands:

| Cover | Shows |
| --- | --- |
| `opaque` | Nothing. |
| `face` | The head, for bushes and stalls. |
| `pole` | The head and shoulders, for posts. |
| `lantern` | A softer falloff along the torso, for lamp posts. |
| `roof` | The top of the character, for roof edges and awnings. |

Pass `mask` to apply the same cutouts to another canvas, such as a depth mask.

## Doors

`paintDoor` animates a door from closed (0) to open (1): sliding doors split in the middle and
hinged doors swing inwards. At night it paints a pool of warm light on the ground and returns
a `Light` to add to the [lighting](rendering.md).

```dart
final spill = paintDoor(canvas, sheet, doorSource, doorRect,
    progress: opening, sliding: true, night: 1 - ambience.day);
if (spill != null) {
  lighting.lights.add(Light(toScreen(spill.at), spill.radius * zoom, spill.power,
      color: spill.color));
}
```

`Light` positions are in screen coordinates. Convert the returned position if you paint in
world coordinates.

## Painted paths

`LanePainter` draws paths along centrelines given in cells, instead of
placing every tile. Points may be half cells to centre a path between two
rows, and segments are horizontal or vertical. `LaneStyle.dirt` and
`LaneStyle.paved` are ready to use; a style is a list of courses, from the
outer verge to the middle, plus speckles or joints. For precomputed curves
use `paintPath` with a `Path` in map pixels. Setting `materialExtra` to zero
keeps the grass under a translucent verge in the lighting mask.

```dart
const painter = LanePainter();
final land = painter.land(map.width, map.height, (x, y) => map.at(Cell(x, y)) == Surface.floor);
painter.paint(groundCanvas, [
  [(4, 2), (4, 9), (12, 9)],
], LaneStyle.paved, width: 24, clip: land, materials: materialCanvas);
```

Paint them once into the cached ground texture. The `clip` keeps them off
water and buildings, and `materials` records the surface for the lighting.
Paths never change collision.

## Interactions and transfers

Resolve terrain first. If it does not handle the interaction, `interactAt` faces the
actor or reads the sign, tries the story handler, then falls back to examination.
Use `traversal` before committing to a crossing. It checks the exit, ability user,
permission and unblocked path together. The game decides when to confirm.

Advance `PassageTimeline.age` in seconds. Once `finished` becomes true, consume the
pending transfer once. `transferTo` calls the host warp with the destination and
orientation. An immediate event takes precedence. Otherwise an accepted `onEnter`
suppresses `after`. An immediate or trailing event takes responsibility for saving.
Set `deferSave` when a separate script will commit the transfer.

## Blocks, conveyors and switches

`moveBlock` checks every newly covered cell on the way to a destination.
Commit the returned box only on success. `conveyorPath` detects loops even
when a belt changes direction. `SwitchBoard.reset` leaves unrelated flags
untouched. Give independent boards distinct keys.

## Moving platforms

`RailNetwork` indexes both directions of each authored route. Supply the currently parked stops and a switch resolver to `board`. Returning null disconnects a switch. The resulting route stays fixed during travel. Use `PlatformRide.platform(t)` for the moving surface and `at(t)` for its passenger. Only the passenger walks the optional `boardFrom` and `exitAt` steps. Commit the final positions after playback. `RailNetwork.next` selects a segment by heading for manually steered platforms.

## Placing objects in a habitat

`HabitatLayout.place` rechecks the full footprint after a menu closes.
`influence` computes category bonuses at the current age. `plan` estimates
the earliest age at which the required counts fit the capacity, assuming
positive contributions. Check the actual geometry separately.

## Proximity signals

`ProximitySignal.nearestOffset` filters a square search area by eligibility
and minimizes Manhattan distance. Ties retain input order. The offset,
direction and strength can drive both a HUD and a sound via `tone`.
