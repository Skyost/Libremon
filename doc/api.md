# API overview

The main classes of every module. Start with the [getting started guide](getting_started.md) if you
are new to libremon.

| Area | API |
| --- | --- |
| [Ground](field.md#ground-and-footprints) | `GroundLattice` interpolates heights and colours at shared tile vertices. `contourAt` traces edge-connected regions, preserving diagonal gaps. `FootprintGrid` fits and reserves multi-cell objects using the game's support predicate. |
| Paths | `GridPathfinder` plans routes using terrain and occupants. `CellReservations` prevents simultaneous arrivals and head-on swaps. |
| Choreography | `StoryStage` coordinates NPC approaches, companions, group walks, dialogue and camera moves. |
| Camera | `CameraRig` follows a target, clamps to map bounds, frames a scene, pans, zooms and shakes. `pose.applyTo` transforms a Flutter canvas. |
| Scenes | `Sequence` chains beats that may wait for input. `Sequence.parallel` runs several at once. `StageWalk` and `StageScene` move characters in cutscenes without triggering anything. |
| Dialogue | `TextReveal` shows text letter by letter with natural pauses and page breaks. `DialogueScript` pages through lines and attaches rewards to pages. `Localizer` and `Catalog` translate messages with variables, plurals and gender variants. |
| Events | `EventRouter` picks the first matching rule by trigger, key, priority and conditions. `inspect` explains why a rule is blocked. `ContactBook` delivers calls and messages from contacts by condition, hour and chance. |
| Field | `FieldMap` (surfaces parsed from text rows), `FieldCollision` (steps, water, ice slides, pushed boulders, jumps, nearest free cell), `Facing`, `FieldGrid` (levels, ramps, covered passages), `FieldLayers` (draw order by depth), `GroundLight` (sun-projected shadows), `Occlusion`, `terrainMask` (47-tile autotiling), `MapLinks` (seams between maps), `defaultArrival`, `paintDoor`, `MapNeighborhood` (queries across seams), `FieldShape` and `CellBox` (multi-cell objects), `FieldScene` (characters showing through scenery), `MapVistas` (neighbouring maps beyond the edges and a camera that eases across seams), `LanePainter` (paths along centrelines) |
| Tiled | `TiledField` reads maps made with the Tiled editor: surfaces, levels, portals, objects and custom properties. `TiledRenderer` composes their layers below and above the characters. `BlockCanvas` records large maps in blocks, so moving a texture window stays cheap. |
| Actors | `WalkCycle` (sprite frames), `Wanderers` (characters roaming, patrolling or looking around), `sightDistance` (line of sight), `FollowerTrail` (a companion one cell behind), `paintEmote` (speech bubbles) |
| Battles | `ReactionEngine` resolves events and their chained reactions in causal order. `RecordingRandom` and `ReplayRandom` replay a battle exactly. `turnOrder` sorts actions by priority and speed. `TypeChart` combines elemental multipliers. `BattleJournal` records a whole battle and replays it row by row. `BattleFilm` keeps what the screen showed, for replays that survive rule changes. `StrategyPlanner` chooses actions for computer opponents by layering strategies. `CombatPose` and `CombatStage` animate hits, stat changes, statuses, faints and switches. Your game defines creatures, techniques and formulas. |
| Combat rules | `battleTargets` selects actors by side. `BattleEffects` tracks stages, statuses and expiry. `BattleSimulation` scores moves with seeded trials. |
| Encounters | `EncounterSteps` rolls step-based encounters with a grace period. `EncounterTable` draws weighted species and levels by time, weather and active events. |
| Activities | `TilePuzzle`, `sharedRank`, `podiumOrder`, `SeriesRewards` |
| Inventory | `InventoryRules` plans purchases, sales and multi-item changes against stack and wallet limits. |
| Economy | `Shop` quotes a dynamic price and checks remaining stock. `Economy` applies multi-currency payments, rewards and consumables. |
| Progression | `growth` applies experience against any level curve. `EvolutionTable` resolves ordered branches built from composable conditions. |
| Party and storage | `Roster` validates additions, transfers, removals and swaps between fixed team and reserve slots. |
| Quests | `QuestLog` tracks prerequisites, conditional objectives, counters and reward claims across saves. |
| Time | `GameClock` tracks play time and calendar days. `WorldTime` runs an accelerated day cycle. `DailyMarker` handles once-a-day rewards. `Ambience` adds weather and visual settings. |
| Settings | `GameSettings` keeps the player's preferences in any `SettingsStore`. |
| Persistence | `SaveCodec` and `SaveSlot` wrap versioned JSON saves. `SaveStore` keeps a backup and falls back to it. |
| Input | `DirectionBuffer` keeps the last pressed direction and turns in place on short taps. |
| Audio | `MusicDirector` plays the track your game selects through any player, pausing in the background. `SoundBank` and `SoundChannels` play packed sound effects on independent layers. |
| Effects | `EffectShaders` draws the bundled shaders: tall grass, water, waterfalls, reflections, ice, window glass, smoke, rain and snow, elemental strikes, dissolving sprites and screen transitions. `CanopyAtlas` bakes tree poses swaying in the wind. `WeatherLayer` adds precipitation, autumn leaves, fireflies and dust. `breeze` gives a shared wind field. `CaveAtmosphere` adds lapping water, drips, light shafts and motes to caves. |
| Elements | `ElementPalette` links your game's elements to an `ElementStyle`: a colour and one of ten `EnergyMotif`s (flame, wave, lightning, frost…). The motif shapes the strike effect and the screen distortion of `LightingPass`. Combine it with `TypeChart` for the rules. |
| Rendering | `LightingPass` is a Flutter canvas post-process for day and night, ten point lights, clouds, materials and relief, contact shadows, depth of field, mist, sun shafts, bloom, grading and biomes. `SurfaceMaps` and `terrainProperties` describe how surfaces react to light. `ShaderPasses` loads and binds your own fragment shaders. `WaterBodies` draws continuous water with foam, `Coastline` and `Shallows` bevelled shores, `RockRelief` cliff strata and cave floors, `GroundDressing` decks, bridges and stairs, `SnowCover`, `Cascade`, `SpriteShadows` casts sun and lamp shadows, `InteriorLight` adds fixtures and shafts. `RectBatch` draws pixel detail in one call and `FrameSlices` spreads baking over frames. Window lighting `ParallaxBackdrop`, `BattleSet` and `BattleFormation` for battle scenery. |
| Interface | `DialogueBox`, `Gauge`, `PlatePainter`, `FramePainter`, `GameMenu`, `QuantityPicker`, `GameTransition`, `ScreenStack`, `PulsingPrompt`, `LocationBanner` and `AtlasView`. Keyboard, touch and gamepad actions. |
| Tools | `FrameProbe` reports frame timings and dropped frames. `MapAudit` checks portals, seams and reachability. `FieldInspector` overlays collision, levels, objects and a grid. `ContactSheet` lays out map reviews. [`ReviewAtlas`](review_atlas.md) plans matching seam views for the offline viewer. `ShaderProbe` renders effects for visual regression. `package:libremon/testing.dart` helps tests play the game. |
