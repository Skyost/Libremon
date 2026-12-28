# libremon documentation

New here? [Build a small scene step by step](getting_started.md), then pick the guide you need.

## Make a world

| Guide | Contents |
| --- | --- |
| [Field](field.md) | Maps, collisions, ice, water, levels, doors, seams between maps |
| [Tiled maps](tiled.md) | Loading and drawing maps made with the Tiled editor |
| [Actors](actors.md) | Walk cycles, wandering characters, line of sight, followers, emotes |
| [Dialogue and events](dialogue.md) | Text, scripts, translations, cutscenes, event rules |

## Add the game

| Guide | Contents |
| --- | --- |
| [Battles](battles.md) | Turn order, type chart, reactions, computer opponents, replays |
| [Adventure systems](adventure.md) | Encounters, party, evolutions, quests, shops, cameras and staged scenes |
| [Game state](game_state.md) | Time, settings, saves, inventory, progression, input |
| [Campaigns](campaigns.md) | JSON catalogues, simulated journeys and balance reports |

## Make it look and sound right

| Guide | Contents |
| --- | --- |
| [Rendering](rendering.md) | Lighting, water, relief, shadows, battle scenery |
| [Effects](effects.md) | Bundled shaders, elements, weather, caves |
| [Interface](ui.md) | Dialogue box, gauges, menus, transitions, world map |
| [Audio](audio.md) | Music and sound effects |

## Go further

| Guide | Contents |
| --- | --- |
| [API overview](api.md) | The main classes of every module |
| [Tools](tools.md) | Map audit, debug inspector, shader and frame probes, test helpers, benchmark |
| [Offline review atlas](review_atlas.md) | Comparing maps and seams between two builds |
| [Field interactions and simulation](fieldkit.md) | Terrain, transfers, caches, puzzles, items, debug commands |
| [Routes, activities and checkpoints](junction.md) | Vehicles, sessions, calendars, menus, music cues, turn effects |

## Conventions

- `package:libremon/libremon.dart` exports everything. You can also import one domain, such as
  `battle.dart` or `field.dart`. `core.dart` holds the rules that run without Flutter.
- Cells are `Cell` (`Point<int>`), with x to the right and y downwards.
- Directions are `Facing.down`, `up`, `left` and `right`, with `delta` and `opposite`.
- Rendering helpers take screen coordinates in logical pixels unless stated otherwise.
- Randomness is always injectable, so tests and replays stay deterministic.
