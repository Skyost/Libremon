## Unreleased

- `DirectionBuffer.consume` now waits for the turn delay before the first step after a turn. Games
  that call it on every frame no longer need their own timer.

- Removed the Flame dependency. Apply a camera pose to a logical canvas with
  `rig.pose.applyTo(canvas, size)`. The host now loads, advances and disposes
  `LightingPass` and passes its scene callback to `render` with the view density.

- Added `ReviewAtlas` and an offline map viewer for comparing builds, inspecting both sides of seams and annotating cells.

- Added battle positions and replacement checks, typed reactions, stable turn queues and phase dispatch.
- Added damage traces, health transitions, target redirection, multi-hit checks and battle event projections.
- Added per-defender tactical selection and reserve evaluation with deterministic tie handling.

- Shared board patterns with Dart atlas tools and added palette and projection controls for waterfalls, cave particles and window lighting.
- Added visual map placements, optional target terrain checks, asymmetric camera margins and two-fighter formations.
- Supported locked puzzle trays and custom goals, scene validity checks and page-by-page contact sheet exports.

- Exposed message catalogs, localization and typography through `core.dart` for Dart command-line tools.

- Added rail networks, passenger rides, stateful map solutions, timed activities, party restrictions, companion rules and recurring quotas.
- Added adaptive PCM beat grids, branching conversations, synchronized stage markers, tabbed menus and grid navigation.
- Added resource priorities, byte budgets, cancellable frame slices, directional tile preload plans, battle checkpoints and delayed slot effects.

- Added optional adaptive lighting resolution, reusable canopy projections and block-based map rendering.
- Skipped absent Tiled foregrounds during preload, budgeted empty cells and rejected impossible path endpoints before searching.

- Added field interactions, transfers, regional navigation, proximity signals, puzzles, habitat layouts and a bounded asynchronous resource pool.
- Added composable item effects, held item operations, reflex windows, distinctions and a local debug command registry.
- Added patrol callbacks, synchronized choreography, conditional queued reactions, causal random draws and verified journal continuations.

- Indexed event rules and moving occupants. Known destinations use A* with timed reservations.
- Added a texture budget for `TiledCache`, indexed reflection rows and shared foreground cutouts.
- Reduced battle journal and reaction dispatch overhead. Added a native benchmark in `tool/benchmark.dart`.

- Added `adventure.dart` with validated JSON catalogues, seeded itineraries, custom duel resolution and balance reports.
- Shared capture, bestiary, training, breeding, incubation, roaming, step effects, calendar and crop rules through `core.dart`.
- Added team restrictions, streaks, decoration bounds, photo composition and bounded albums.
- Added incremental save migrations, domain validators, recovery and queued backup writes.

- Added `advanceStep` for smooth consecutive steps, `FieldIndex` for visible scenery and
  `TiledCache.preload` for progressive loading across map seams.
- Cached water rows, shore edges, particle seeds and character occupancy. Lighting skips
  unused sources and masks. Added optional render scaling and frozen menu backgrounds.
- Press R in Meadow to change the field resolution.
- Added Dart-only rules through `core.dart`, domain imports and a seeded command-line battle simulator.
- Added grid pathfinding with reservations, cutscene choreography, a camera rig and contextual encounters.
- Added composable evolution rules, team and reserve slots, quest persistence, shops and consumables.
- Added multi-target selection, timed battle effects, stat modifiers and action ranking.
- Added paged menus, quantity selection, screen transitions and keyboard, touch and gamepad controls.
- Added rectangular Tiled cells and scaled companion paths, grass interactions and object placement.
- Added `CombatPose` and `CombatStage`, battle reactions computed from what changed on screen.
- Added `ScreenStack`, screens with a back stack that remembers each cursor, and `PulsingPrompt`.
- Added `CaveAtmosphere`: lapping water, drips, light shafts, embers and motes, cold mist.
- Added `Localizer` and `Catalog`: JSON catalogs with fallbacks, variables, plurals and select.
- Map layers can be composed over several frames within a time budget (`TiledBake`, `TiledRenderer.warm`).
  `TiledCache.pin` keeps visible maps, and `MapVistas.preloadOrder` ranks the seams ahead of the player.
- Added `Coastline` and `Shallows`: one bevelled outline for the bank, the water and the foam,
  authored shores, shallow shelves, pebbles and quay shadows. `WaterBodies.paint` takes a `clip`.
- Added `RockRelief`, procedural strata for cliffs and cave walls.
- Added `BattleSet` and `BattleFormation` for battle scenery and combatant placement.
- Added `SaveStore`, a primary save with a backup over a key-value store, and `FieldCollision.resumeCell`.
- Added `GroundDressing` (decks, piers, bridges, stepping stones, stairs), `SnowCover` and `Cascade`.
- `RockPalette` has seventeen palettes with floor and vein colours, and `RockRelief.paintFloor` lays gravel.
- Added `LocationBanner` for place names and `AtlasView`, a world map for `RegionalAtlas`.
- Added `RectBatch`, many rectangles in one draw call. Gravel floors, decks, shore foam and cave water
  use it: up to ten times faster to record. `SnowCover` keeps its mesh, `Coastline` samples its
  details on first use and `WaterBodies.contour` no longer allocates per edge.
- `RockRelief.paint` and `paintFloor` take a `region` to bake a map over several frames with the
  same result. The relief now draws its detail from a per-cell hash, so its pattern changed.
- Added `FrameSlices`, steps spread over frames within a time budget, which `TileRecording`
  and `TiledRenderer.warm` now use; `TiledBake.run` bakes one layer.
- Added `cellHash`, `cellBounds` and `cellRegions`. Rock relief, gravel floors, cave water, shore
  pebbles and stepping stones share the hash, so the gravel and cave patterns changed.
- `LanePainter` keeps the speckles and joints of a route: paths draw up to 80 times faster.
  `RectBatch.build` and `drawMesh` keep a mesh to draw many times. `Cascade` and `stairs` are
  batched.
- Breaking: `CaveAtmosphere.tileSize` is a `Size`, and `Cascade` takes a `tileSize` instead of
  `scale`, like the other painters.
- Added `paintPixels` and `countPixels` to `package:libremon/testing.dart`.
- Added `BlockCanvas` and `TileRecording.blocks`, which record a large map as one picture per
  block, and `TileBlocks.rasterize`: moving a texture window replays only the new blocks, 30 times
  faster on a 4096 pixel map.
- Added `FrameProbe`, which reports frame timings and dropped frames with labelled marks.
- `TilePreloadPlan` takes `warps`, doors with their arrival area, and `leadFor` turns a speed into
  a look-ahead. `MapLinks.neighbourBounds` lists every linked map, drawn across the edge or not.
- Added `ContactSheet`, `ShaderProbe` and `imageDifference` for visual reviews and regressions.
- Added `MapVistas`: neighbouring maps drawn beyond the edges and a camera that eases across seams.
- Added `WaterBodies` (continuous water with rounded shores and foam) and `LanePainter` (paths
  along centrelines).
- Added `SpriteShadows` (sun and lamp shadows) and `InteriorLight` (fixtures, rows of lamps, shafts).
- Added `StrategyPlanner`, layered strategies for computer opponents, and `ContactBook`, messages
  from contacts with conditions, hours, chance and a saved random generator.
- Updated the meadow example to stage the keeper's greeting and wait for lighting before drawing.
- The meadow example speaks English and French (L) and can turn into a cave (C).
- `example/lib/probe.dart` renders every bundled shader to PNG files.
- The meadow pond is one continuous body of water, characters cast sun and lamp shadows, and a
  paved walk leads to the house.
- First extraction: sequences, dialogue scripts, event routing, grid metadata, draw ordering,
  ground shadows, step encounters, inventory transactions, experience curves, world time,
  ambience, save envelopes, input buffering, audio queueing, point lights and shader passes.
- Field maps and grid collision with water, ice, boulders and jumps.
- Battle building blocks: causal reaction engine, replayable randomness, turn order, type chart.
- `LightingPass`, a day and night post-process for game cameras.
- Effect shaders: grass, water, waterfalls, reflections, ice, glass, smoke, precipitation,
  elemental energy, dissolve and transitions, with typed helpers in `EffectShaders`.
- `WeatherLayer`, `CanopyAtlas` and `breeze`.
- Element styles: `ElementPalette`, `ElementStyle` and ten `EnergyMotif`s, also driving the
  impact distortion of `LightingPass`.
- Text reveal, autotiling masks, seams between maps and arrival rules.
- Actors: walk cycles, wandering characters, line of sight, followers and emotes.
- Door animations with light spilling out at night.
- Full `LightingPass`: materials, relief, contact shadows, depth of field, mist, sun shafts,
  bloom, grading and biomes, with `SurfaceMaps` and `terrainProperties`.
- `BattleJournal`, to record a battle and check its replay row by row.
- Audio: `MusicDirector`, `SoundBank` and `SoundChannels`, independent of any audio plugin.
- Interface: `DialogueBox`, `Gauge`, `PlatePainter` and `FramePainter`.
- `TilePuzzle`.
- Tools: `MapAudit` and `FieldInspector`.
- Tiled maps: `TiledField`, `TiledRenderer` and `TiledCache`.
- Multi-cell objects (`FieldShape`, `CellBox`), `FieldScene` with see-through scenery, and
  `MapNeighborhood`.
- Staged walks for cutscenes: `StageWalk`, `StageTurns` and `StageScene`.
- `BattleFilm` and `FilmPlayer`.
- Window lighting and `ParallaxBackdrop`.
- `GameSettings` and `SettingsStore`.
- Test helpers in `package:libremon/testing.dart`.
- Documentation in `doc/`.
- A playable example.
