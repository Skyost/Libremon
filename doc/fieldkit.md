# Field interactions, resources and simulation

All the rules below are available through `package:libremon/core.dart` on the Dart VM.
The Flutter entry point `libremon.dart` re-exports them too. For smaller
imports, use the libraries in the table.

| Library | APIs | What the game supplies |
| --- | --- | --- |
| `field.dart` | `interactAt`, `traversal` | Actor lookup, obstacle exits, access checks and actions |
| `field.dart` | `PassageTimeline`, `transferTo` | Door, stairs or warp, target cell, facing and event handlers |
| `field.dart` | `RegionalAtlas`, `MapMarkers` | Landmark bounds, travel rules and saved marker flags |
| `field.dart` | `moveBlock`, `conveyorPath`, `SwitchBoard` | Footprints, forced movement, door groups and switches |
| `field.dart` | `HabitatLayout`, `ProximitySignal` | Placement rules, age bonuses, targets, sound and UI |
| `actors.dart` | `Wanderers` | Movement policy, collision and sight checks |
| `cinematics.dart` | `Choreography`, `StoryStage.choreograph` | Action durations, distances and synchronization barriers |
| `resources.dart` | `ResourcePool` | Asset keys, batch decoding, ownership and eviction |
| `inventory.dart` | `ItemUse`, `EquipmentSlot`, `restoreSpent`, `adjustTraining` | State accessors, effects, exceptions and stack accounting |
| `activities.dart` | `ReflexWindow` | Delay, difficulty, empty casts and input clock |
| `progression.dart` | `Distinction`, `Records` | Award conditions, saved counters and medal bits |
| `battle.dart` | `ReactionEngine`, `BattleJournal`, `BattleSimulation` | Effects, commands, snapshots, copied states and scores |
| `tools.dart` | `DebugCommand`, `DebugCommands` | Local commands, guards, error messages and host UI |

## From interaction to arrival

Resolve terrain first. If it does not handle the interaction, `interactAt` faces the
actor or reads the sign, tries the story handler, then falls back to examination.
Use `traversal` before committing to a crossing. It checks the exit, ability user,
permission and unblocked path together. The game decides when to confirm.

Advance `PassageTimeline.age` in seconds. Once `finished` becomes true, consume the
pending transfer once. `transferTo` calls the host warp with the destination and
orientation. An immediate event takes precedence. Otherwise an accepted `onEnter`
suppresses `after`. An immediate or trailing event takes responsibility for saving.
Set `deferSave` when a separate script will commit the transfer.

Build the atlas when opening the map and again when unlocks change. `visible`
controls discovery and `travelOnly` additionally filters by `canTravel`. Handle an
empty `spots` list before choosing a selection. Use stable place IDs and a unique
`MapMarkers.prefix` per region.

## Movement and puzzles

During a step `Wanderers.at` includes the source and the destination. Check `from`
to distinguish a reservation from an occupant. Use `onMove` to update the visible
actor, `onTurn` for facing and `onStop` for a sight check. Return true from
`onStop` to interrupt the tick when a new scene starts.

For a scripted sequence, each map in the score is a phase. Participants run in
parallel. A phase waits for its longest track. The integer in each cue is a repeat
count. Authored tracks use fixed distances, so use the pathfinder when obstacles
can move during play.

```dart
final score = Choreography<String, String>(
  stage.positions,
  [
    {'guide': [('walk', Facing.right, 2)], 'friend': [('walk', Facing.right, 1)]},
    {'guide': [('turn', Facing.down, 1)], 'friend': [('walk', Facing.right, 1)]},
  ],
  seconds: (action) => action == 'turn' ? .1 : .2,
  distance: (action) => action == 'turn' ? 0 : 1,
  gap: .05,
);
stage.play([stage.choreograph(score)]);
```

`moveBlock` checks every newly covered cell on the way to a destination.
Commit the returned box only on success. `conveyorPath` detects loops even
when a belt changes direction. `SwitchBoard.reset` leaves unrelated flags
untouched. Give independent boards distinct keys.

`HabitatLayout.place` rechecks the full footprint after a menu closes.
`influence` computes category bonuses at the current age. `plan` estimates
the earliest age at which the required counts fit the capacity, assuming
positive contributions. Check the actual geometry separately.

## Cache ownership

Use one key per independently disposable bundle. Await `sync` when the caller
needs to draw immediately. Otherwise use `ready` and subscribe to `onReady`.
Simultaneous requests share a load. An unsuccessful batch releases partial
resources and a later request can retry. Pass neighbors in `ahead` in priority
order. The capacity is a soft limit while visible keys exceed it.

```dart
final pool = ResourcePool<int>(
  capacity: 48,
  load: loadBundles,
  release: releaseBundle,
  onReady: requestRepaint,
);
await pool.sync([3, 5], ahead: [2, 4, 6]);
// Between frames, after releasing any previous paint references.
pool.trim();
// When the session ends.
pool.dispose();
```

Keep references used by permanent scenery outside the eviction set. A host
that shares underlying textures across bundles must track their ownership.
Call `seed` only for fully loaded bundles. Disposing the pool also reclaims
late completions without starting a redraw.

## Items, signals and progress

`ItemUse.apply` checks the global target condition, runs every effect in
order and reports whether any effect changed the target. Debit one item on
success. For a held item, use `EquipmentSlot.canTrigger` again just before
a queued effect. `exchange` checks restrictions on both slots before either
write. `consume` remembers the spent item and `restore` requires a free slot.

`ProximitySignal.nearestOffset` filters a square search area by eligibility
and minimizes Manhattan distance. Ties retain input order. The offset,
direction and strength can drive both a HUD and a sound via `tone`.
`ReflexWindow.at` accepts input from the cue up to, but excluding, the
deadline. Empty encounters skip the delay draw.

Keep counters, medals and awards in the game's save. `Distinction.grant`
returns true only on first grant. `Records.trophies` returns each threshold
crossed since the prior score.

## Verified battle branches and local tools

See [Battles](battles.md) for recording and replay. `reactWhen` checks a
queued effect at execution time. A skipped effect uses no event ID.
Use `causalRandom` with `cause: () => engine.current?.id` to attribute
draws to their events. If the game records the command inside its executor,
pass `executeRecordsCommand: true` during replay. The executor must advance
the journal on each invocation.

After a complete replay call `resumeRecording` on the new journal, then bind
a new random source for the continuation. Keep the original journal and
its random source untouched. `BattleSimulation.rank` uses the same trial
seeds for each candidate and expects an isolated copy per trial. Replaying a
prefix trades speed for a check of every transition on long histories.

`DebugCommands` exposes only registered handlers. `DebugCommand.syntax`
validates argument count. Check ranges and permissions before changing state.
Use `blocked` to recheck availability on every command and `?` for help.
The host owns pause, focus, release-build gating and save policy.

Run `flutter test test/fieldkit_test.dart` for executable examples.
