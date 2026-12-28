# libremon

A Flutter toolkit for grid-based RPGs and creature-collecting games.

![A hero talking to a guide next to a lake](doc/screenshot.png)

You bring the maps, creatures, texts and art. libremon handles movement, collisions, dialogue,
battles, saves, lighting and more. Use the parts you need: it is a set of classes, not a framework
that takes over your app.

## Try it

The scene above is the [example app](example), about 400 lines without any image file.

```sh
git clone https://github.com/Skyost/Libremon.git
cd Libremon/example
flutter run -d chrome
```

Walk with the arrow keys and press space to talk.

## Install

libremon is not on pub.dev yet. Add it to your `pubspec.yaml` from GitHub:

```yaml
dependencies:
  libremon:
    git: https://github.com/Skyost/Libremon.git
```

## A first taste

Draw a map with text, then find a way through it:

```dart
import 'package:libremon/core.dart';

void main() {
  final map = FieldMap.parse(
    ['.....', '.###.', '.....'],
    {'.': Surface.floor, '#': Surface.wall},
  );
  final collision = FieldCollision(map);

  print(collision.destination(const Cell(0, 0), Facing.right)); // Point(1, 0)
  print(collision.destination(const Cell(1, 0), Facing.down)); // null, there is a wall

  final path = GridPathfinder(collision).path(const Cell(2, 0), const Cell(2, 2));
  print(path?.length); // 7 cells, including both ends
}
```

Next, [build the example step by step](doc/getting_started.md).

## What you can build

| You want | Read |
| --- | --- |
| Maps, collisions, ice, water and doors | [Field](doc/field.md) and [Tiled maps](doc/tiled.md) |
| Characters that walk, wander and follow | [Actors](doc/actors.md) |
| Dialogue, story events and cutscenes | [Dialogue and events](doc/dialogue.md) and [Cutscenes and camera](doc/cinematics.md) |
| Turn-based battles | [Battles](doc/battles.md) |
| Encounters, parties and evolutions | [Creatures and party](doc/creatures.md) |
| Inventory, shops and quests | [Items, shops and quests](doc/economy.md) |
| Saves, settings, time and input | [Game state](doc/game_state.md) |
| Day and night, water, weather and shaders | [Rendering](doc/rendering.md) and [Effects](doc/effects.md) |
| Menus, gauges, music and sound | [Interface](doc/ui.md) and [Audio](doc/audio.md) |

The [documentation](doc/README.md) lists every guide, and the [API overview](doc/api.md) every main class.

## Status

The API is young and will change before 1.0. Pin a commit if you depend on it.

## License

libremon is released under the [GNU General Public License v3.0](LICENSE). If you distribute a game
that uses it, the GPL applies to that game's code too.
