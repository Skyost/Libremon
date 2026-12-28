# Getting started

This guide explains the [example app](../example): a hero walks around a small valley and talks to
a guide. It takes three files:

| File | Role |
| --- | --- |
| [`world.dart`](../example/lib/world.dart) | The rules: map, movement, events, dialogue |
| [`world_painter.dart`](../example/lib/world_painter.dart) | The drawing |
| [`main.dart`](../example/lib/main.dart) | The clock, the keyboard and the dialogue box |

libremon never runs your game loop. You own the state, call `tick` on the parts you use and draw the
result. The snippets below are shortened, and the files hold the complete code.

## 1. Draw a map with text

Each character is a cell. The legend says what it does.

```dart
final map = FieldMap.parse(
  ['#####', '#..~#', '#####'],
  {'.': Surface.floor, '#': Surface.wall, '~': Surface.water},
);
```

For larger maps, use the [Tiled editor](tiled.md).

## 2. Decide where the hero can go

`FieldCollision` reads the terrain. `occupied` adds what moves or stands on it, here the guide.

```dart
final collision = FieldCollision(map, occupied: (cell) => cell == guide);

final Cell? next = collision.destination(hero, Facing.right);
```

`next` is `null` when something blocks the way.

## 3. Walk smoothly

`DirectionBuffer` remembers the keys held. A short tap turns the hero without a step.

```dart
input.press(Facing.right, facing: facing); // key down
input.held.remove(Facing.right);           // key up
```

Between two steps, ask it for the next move:

```dart
final move = input.consume(facing); // null when there is nothing to do
if (move != null) {
  facing = move.direction;
  if (!move.turnOnly) {
    // Start a step towards collision.destination(hero, facing).
  }
}
```

Call `input.advance(seconds)` on every frame. After a `turnOnly` move, `consume` returns `null` for a
moment, to leave the player time to release the key.

During a step, `advanceStep` moves the progress from 0 to 1. It returns the time left once the hero
arrives, so that consecutive steps stay smooth. `_walk` and `_startStep` in `world.dart` put this
together.

## 4. Follow the hero

The camera works in world units, here 32 per cell. `bounds` keeps it inside the map.

```dart
final camera = CameraRig(
  viewport: const Point(480, 320),
  zoom: 1.5,
  bounds: Rectangle(0, 0, map.width * tile, map.height * tile),
);
camera.follow(() => (heroPosition + const Point(.5, .5)) * tile);
```

Call `camera.tick(seconds)` every frame and `camera.resize` when the window changes. Before drawing
the world, apply the camera to the canvas:

```dart
camera.pose.applyTo(canvas, size);
```

## 5. React to the player

An `EventRule` has a name, a trigger, an action and optional conditions. The first rule whose
conditions all hold runs.

```dart
final events = EventRouter<World>([
  EventRule(
    'first meeting',
    (Trigger.interact, 'guide'),
    (world) {
      world.metGuide = true;
      world.say('Welcome to the valley!');
    },
    when: {'has not met the guide': (world) => !world.metGuide},
  ),
  EventRule(
    'small talk',
    (Trigger.interact, 'guide'),
    (world) => world.say('The lake is lovely today, is it not?'),
  ),
]);

events.dispatch((Trigger.interact, 'guide'), world);
```

If a rule does not run, `events.inspect` tells which condition blocks it.

## 6. Show the dialogue

`TextReveal` prints the text letter by letter and splits it into pages. `DialogueBox` displays it.

```dart
message.show('Welcome to the valley!');
message.tick(seconds);               // every frame
final open = message.advance();      // on space: false after the last page
```

```dart
DialogueBox(reveal: message, speaker: 'Guide', style: textStyle, onAdvance: interact)
```

## 7. Run it all

A Flutter `Ticker` calls `world.tick(seconds)` on every frame. `World` is a `ChangeNotifier`, so
the painter and the dialogue box refresh by themselves. See
[`main.dart`](../example/lib/main.dart).

The rules never touch the screen, so you can [test them](../example/test/world_test.dart) without
drawing anything.

## Next steps

- Replace the shapes with sprites, using [walk cycles](actors.md).
- Add other characters and [cutscenes](cinematics.md).
- Light the scene with [day and night](rendering.md).
- Start a [battle](battles.md).
- [Save the game](game_state.md).
