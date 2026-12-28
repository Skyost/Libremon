# Cutscenes and camera

## Sequences

`Sequence` chains beats. A beat is a function receiving `next`, called when it is done, so a
beat may wait for an animation, a message or a choice.

```dart
final scene = Sequence();
scene.play([
  (next) => walk(keeper, to: door, then: next),
  (next) => say('See you tomorrow!', then: next),
  Sequence.parallel([
    (next) => fadeOut(then: next),
    (next) => playJingle(then: next),
  ]),
], then: endCutscene);
```

`cancel` stops a running sequence: late callbacks from it are ignored.

## Staged walks

`StageWalk` moves a character along straight segments during a cutscene. It is pure
presentation: it never takes real steps, so it cannot start an encounter, open a door or move
a follower. Commit the final cell yourself once the scene ends.

```dart
final scene = StageScene({
  'keeper': StageWalk([keeper, const Cell(14, 4)], Facing.left, delay: .5, pace: .2),
  'player': StageTurns(player, [Facing.up, Facing.right]),
});

// Each frame:
if (scene.tick(dt)) onSceneEnd();
final pose = scene.pose('keeper'); // from, to, facing, progress, alternate
```

`delay` waits before the first step, facing `before`. `behind(from)` gives the same walk one
cell behind, for a companion. `StageTurns` turns in place without advancing walking frames.

## Story stage

`StoryStage` plans the walks of a cast on the map and moves the camera with them.

```dart
import 'dart:math';
import 'package:libremon/core.dart';

final map = FieldMap.parse(
  ['.....', '..#..', '.....'],
  {'.': Surface.floor, '#': Surface.wall},
);
final paths = GridPathfinder(FieldCollision(map));
final rig = CameraRig(viewport: const Point(100, 64));
final stage = StoryStage<String>(paths, camera: rig)
  ..enter('guide', const Cell(4, 1), Facing.left)
  ..enter('hero', const Cell(0, 1), Facing.right);

void greet(void Function(Continue) dialogue) {
  stage.play([
    Sequence.parallel([
      stage.approach('guide', 'hero'),
      stage.pan(const Point(48, 48), zoom: 1.4),
    ]),
    dialogue,
    stage.move({'guide': const Cell(4, 1)}),
  ]);
}
```

- `StoryStage.move` plans several actors together. `escort` leads a companion one
  tick behind and `perform` accepts authored walks. Combine one choreography and a
  camera beat using `Sequence.parallel`. An impossible scripted move throws
  `StateError`. Use `paths.plan` first for optional moves.
- Call `stage.tick(dt)` once per frame during playback. It advances the attached
  camera too. Render `stage.pose(id)`, then commit `stage.positions` to game state
  only if desired. Call the dialogue continuation on dismissal. `cancel()` invalidates
  old callbacks and drops unfinished walks.

### Choreography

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

### Markers

Pass `StageMarker` entries to `StoryStage.perform` or `choreograph`. Sound, animation, light and camera share the scene clock. Equal timestamps run in declaration order. Crossing multiple markers in a frame updates the actor poses before each callback. Cancelling also clears the remaining markers.

## Camera

`CameraRig` follows a target, stays inside the map, pans, zooms and shakes. The
[getting started guide](getting_started.md#4-follow-the-hero) shows a first setup.

Outside a cutscene, call `rig.follow` with a world-space target, then `rig.tick(dt)`.
Use `resize` when the viewport changes, `limit` for map bounds, `frame` for a
group shot and `shake` for a short impact. A pan takes control until the next
`follow`. Import `rendering.dart` for `rig.pose.applyTo(canvas, viewport)` and
`rig.pose.project(worldPoint, viewport)`. Save and restore around the transform.
