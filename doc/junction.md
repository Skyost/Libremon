# Routes, activities and battle checkpoints

Use `package:libremon/core.dart` for the rules on the Dart VM. The texture planning API also needs `package:libremon/tiled.dart` and `dart:ui`.

## Routes that change the map

`RailNetwork` indexes both directions of each authored route. Supply the currently parked stops and a switch resolver to `board`. Returning null disconnects a switch. The resulting route stays fixed during travel. Use `PlatformRide.platform(t)` for the moving surface and `at(t)` for its passenger. Only the passenger walks the optional `boardFrom` and `exitAt` steps. Commit the final positions after playback. `RailNetwork.next` selects a segment by heading for manually steered platforms.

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

## Sessions, companion reactions and calendar

- `PartyRestriction.enter` checks eligibility and saves the inactive party and indices. Call `restore` with the active members in selection order. The selected members keep their progress. Persist the partition if a save can occur during the activity.
- `ActivitySession` counts optional resources and tracks the deadline. Check `reason` at a safe boundary, such as the end of a battle. The first successful `close` restores the host state once. Keep the saved start time even when the game was closed.
- `EventSchedule` combines civil `WeeklyWindow` periods with optional absolute opening and expiry instants. Expiry is exclusive. `left` previews the quota. Call `claim` with fresh time after the last prompt. Persist the supplied flags and keep each schedule ID unique. An overnight window charges the opening date.
- `CompanionReaction.choose` tests predicates in authored order. Each eligible row draws once, including a 100% entry. Supply a seeded generator and a `CompanionContext` for reproducible reactions. The host chooses mood and relationship scales.

## Choices and timing

`TabMenu.refresh` applies every filter before grouping and sorting. Each tab keeps its own cursor. `reorder` retains the selected item by default. `MenuGrid` traverses a fixed grid of pages with horizontal wrapping. `DialogueScript.branch` builds a conversation from named nodes. Text and labels accept `{{key}}` substitutions. Each reply may have a condition, an action and a destination. Choices are checked again on selection. Old callbacks are ignored after a reply or cancellation.

Pass `StageMarker` entries to `StoryStage.perform` or `choreograph`. Sound, animation, light and camera share the scene clock. Equal timestamps run in declaration order. Crossing multiple markers in a frame updates the actor poses before each callback. Cancelling also clears the remaining markers.

`AdaptiveScore.grid` projects tempo changes onto the intro and repeating section separately. Feed `markers` to the audio backend in PCM frames. Mix the layers at the same sample cursor, splitting buffers at the loop boundary. The backend chooses the gain ramps and applies pending level changes at a marker. `strike` adds a mono PCM16 little-endian voice to a layer without spilling across the loop point.

## Caches

`ResourcePool.sync` pins visible keys, orders each group by descending priority and admits speculative keys using known sizes. `bytesOf` measures a loaded bundle. A first load can exceed `maxBytes` until `trim` runs between frames. Count shared or permanent textures outside the pool. With `batchSize`, one queue serves all requests and `nextFrame` yields between slices. `cancelWhere` removes queued work. Running decodes finish and release their results unless requested again. `discardStale` applies this rule to every new view. Release callbacks must tolerate partially loaded bundles.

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

## Battle continuations

```dart
final search = BattleSimulation<List<int>, int>(
  copy: List.of,
  resolve: (s, action, rng) => s..add(action + rng.nextInt(4)),
  evaluate: (s) => s.last.toDouble(),
);
final point = search.checkpoint([2, 4]);
final scores = await search.rankFrom(point, [1, 3], trials: 8, seed: 7);
final branch = await point.restore();
```

Take checkpoints between commands. Supply a deep copier that preserves internal aliases. `SimulationCheckpoint.capture` also accepts an asynchronous copier. Every trial starts from the same private state and each candidate gets the same sequence of trial seeds. A checkpoint lives in memory. Keep the verified journal for durable replays. `BattleJournal.packHistory` freezes a completed recording prefix in a string so VM copies can share its bytes. Reading or exporting the journal reconstructs those rows.

Own `TurnEffects` on the entity that should keep the timer. A field slot retains a delayed effect across a switch. Use `advance` once per key for phase-specific dispatch, or `endTurn` once for a whole collection. `BattleEffects.endTurn` separates due triggers from expired modifiers. Dispatch effects after ticking so newly scheduled actions start on the next turn.

Run `flutter test test/junction_test.dart` for examples and edge cases.
