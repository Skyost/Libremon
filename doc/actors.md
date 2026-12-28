# Actors

## Walk cycle

`WalkCycle` picks the frame of a walking character from the step progress. Sheets have one
row of `framesPerDirection` frames per direction, in `directionOrder`, then the running rows.
Frame 0 of each row is the neutral pose, frames 1 and 3 the two strides.

```dart
const cycle = WalkCycle();
final index = cycle.frame(facing, progress: stepProgress, alternate: leftFoot);
```

Toggle `alternate` on every step so the feet take turns. `hopFrame` gives a two-frame hop for
small creatures, `heading(from, to, fallback)` the direction of a move, and `flapFrame` a
wing-beat sequence for flying creatures.

## Continuous walking

Use `advanceStep(progress, duration, dt)` with durations in seconds. When
a step ends between frames it returns the unused time in `remaining`.
Process the arrival once, check events and collision, then spend that
time on the next step if the direction is still held. Stop on blocked
movement, a turn, an encounter or a new scene. This keeps the character
moving at the same speed across different refresh rates.

Synchronise the follower after each completed step and bound catch-up time after a pause.

## Wandering characters

`Wanderers` moves characters on their own around a home cell. It owns its random generator,
so waiting in a town never changes the outcome of encounters or battles.

```dart
final crowd = Wanderers<String>(seed: 381)
  ..add(Wanderer('baker', const Cell(8, 4), behavior: WanderBehavior.roam, rangeX: 2))
  ..add(Wanderer('guard', const Cell(3, 9),
      behavior: const WanderBehavior.look([Facing.left, Facing.down])));

// Each frame:
final settled = crowd.tick(dt,
    idle: !cutscene,
    canEnter: (w, from, to) => collision.standable(to) && to != player);
```

| Behaviour | Moves |
| --- | --- |
| `lookAround` | Turns in place. |
| `roam` | Walks in any direction within `rangeX` and `rangeY`. |
| `vertical`, `horizontal` | Walks along one axis. |
| `sentry` | Walks straight ahead without pausing, turning only when blocked. |
| `spinClockwise`, `spinCounterClockwise` | Turns a quarter at a time. |
| `WanderBehavior.look([...])` | Alternates between the given directions. |

`tick` returns the characters that just finished a step or a turn: check what they see then.
`Wanderer.progress` and `from` animate the step, and `shownFacing` inserts an intermediate
direction during a half turn.

Mark the cells of wanderers as occupied in your `FieldCollision`:
`occupied: (p) => crowd.at(p) != null`.

During a step `Wanderers.at` includes the source and the destination. Check `from`
to distinguish a reservation from an occupant. Use `onMove` to update the visible
actor, `onTurn` for facing and `onStop` for a sight check. Return true from
`onStop` to interrupt the tick when a new scene starts.

## Line of sight

```dart
final distance = sightDistance(
  from: watcher.cell,
  facing: watcher.facing,
  range: 4,
  target: player,
  canEnter: (from, to) => collision.standable(to),
);
if (distance != null) {
  // Walk next to the player, then talk.
  final path = approachPath(watcher.cell, watcher.facing, distance);
}
```

The view stops at the first cell that cannot be entered.

## Followers

`FollowerTrail` keeps a companion one cell behind a leader.

```dart
final trail = FollowerTrail(start, cellSize: const Size(48, 24));

// When the player starts a step:
trail.step(next, facing: facing, free: collision.standable);
// While the step runs:
trail.progress = stepProgress;

final leaderFoot = trail.leaderAt(groundOf);
final followerFoot = trail.followerAt(groundOf);
final followerFacing = trail.followerFacing;
```

Use the width and height in the same world units as `groundOf`. The two axes scale
independently. The default 32 × 32 keeps existing walks unchanged. For a Tiled map,
pass `renderer.cellSize` to both `FollowerTrail` and `EffectShaders.grass`.

When the leader turns back into the follower's cell, both pass each other on a free side
lane, or share the lane in a corridor. The logical cells never overlap. Call `reset` after a
warp.

### Companion reactions

`CompanionReaction.choose` tests predicates in authored order. Each eligible row draws once, including a 100% entry. Supply a seeded generator and a `CompanionContext` for reproducible reactions. The host chooses mood and relationship scales.

## Emotes

`paintEmote` draws a speech bubble with a 7×7 pixel glyph above a character. `emotePop`
gives the pop-in and fade-out over its life.

```dart
paintEmote(canvas, head, EmoteGlyph.exclamation, pop: emotePop(age), scale: 2);
```

Glyphs: `heart`, `happy`, `sparkle`, `sad`, `ellipsis`, `upset`, `music`, `question`,
`exclamation`, `shock` and `drop`. Create your own with `EmoteGlyph(rows, color)`, one 7-bit
integer per row. `paintActionBurst` draws a short burst when a character interacts.
