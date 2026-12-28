# Combining adventure systems

## Imports

Every library below lives under `package:libremon/`. The Flutter umbrella remains
[`libremon.dart`](../lib/libremon.dart). The existing test helpers use `testing.dart`.

| Need | Entry points |
| --- | --- |
| Rules on the Dart VM | `core.dart` |
| [Catalogues and campaign simulation](campaigns.md) | `adventure.dart` |
| Team building and combat | `battle.dart`, `encounters.dart`, `roster.dart`, `progression.dart` |
| Story and game state | `activities.dart`, `cinematics.dart`, `events.dart`, `quests.dart`, `persistence.dart`, `time.dart` |
| Transactions and controls | `inventory.dart`, `economy.dart`, `input.dart`, `camera.dart` |
| Field and presentation in Flutter | `field.dart`, `actors.dart`, `tiled.dart`, `rendering.dart`, `effects.dart`, `dialogue.dart`, `ui.dart`, `audio.dart`, `settings.dart`, `tools.dart` |

`core.dart` includes the data and algorithms from mixed domains, including `FieldMap`,
`FieldCollision`, `TileMetrics`, `DialogueScript`, `Wanderers` and `MapAudit`. It has no
Flutter or `dart:ui` imports. The package still declares Flutter dependencies.
Run `flutter pub get` once before using the pure Dart commands below.

## Paths, scenes and cameras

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

- `path` returns the start and one cell per tick. A repeated cell means wait. `search`
  accepts a goal predicate. Both obey the collision grid, ramps, ice and the optional
  avoid set. Set `water: true` for water travel.
- Use `plan(starts, goals)` for a group. Supply only external obstacles to
  `FieldCollision`. Actors without a goal remain parked. Use `CellReservations.reserve`
  to plan around a known route. A cell cannot have two visitors at the same tick
  and actors cannot pass through one another by swapping edges.
- Group planning retries different leaders within a bounded search. A null result
  leaves the party untouched. A different beat order may make a crowded scene possible.
- `StoryStage.move` plans several actors together. `escort` leads a companion one
  tick behind and `perform` accepts authored walks. Combine one choreography and a
  camera beat using `Sequence.parallel`. An impossible scripted move throws
  `StateError`. Use `paths.plan` first for optional moves.
- Call `stage.tick(dt)` once per frame during playback. It advances the attached
  camera too. Render `stage.pose(id)`, then commit `stage.positions` to game state
  only if desired. Call the dialogue continuation on dismissal. `cancel()` invalidates
  old callbacks and drops unfinished walks.
- Outside a cutscene, call `rig.follow` with a world-space target, then `rig.tick(dt)`.
  Use `resize` when the viewport changes, `limit` for map bounds, `frame` for a
  group shot and `shake` for a short impact. A pan takes control until the next
  `follow`. Import `rendering.dart` for `rig.pose.applyTo(canvas, viewport)` and
  `rig.pose.project(worldPoint, viewport)`. Save and restore around the transform.

## Encounters, evolution and storage

```dart
final table = EncounterTable<String>([
  EncounterSlot('sprout', weight: 5, minLevel: 2, maxLevel: 4),
  EncounterSlot('moth', weight: 3, minLevel: 4,
      when: (c) => c.during(20, 5) && c.weather == Weather.clear),
  EncounterSlot('visitor', weight: 1, minLevel: 6, priority: 1,
      when: (c) => c.events.contains('festival')),
]);
final roll = table.draw(EncounterContext(hour: 23, events: ['festival']), Random(42));
```

Call `draw` after the step check in `EncounterSteps`. Only the highest eligible
priority participates. Within it, weights add and both level bounds are inclusive.
Pass a fresh context when time, weather, the encounter method or temporary events
change. An empty table returns null without touching the random stream.

```dart
typedef Facts = EvolutionFacts<String>;
final mature = Condition<Facts>((f) => f.level >= 12);
final grove = Condition<Facts>((f) => f.location == 'grove' && f.party.contains('moth'));
final stone = Condition<Facts>((f) => f.item == 'sunstone');
final growth = Condition<Facts>((f) => (f.stats['power'] ?? 0) >= 20);
final branches = EvolutionTable<String, Facts>([
  EvolutionRule('canopy', mature & (grove | stone) & growth),
  EvolutionRule('bud', mature & stone.not),
]);
```

`options` enumerates matching branches in order. `resolve` picks the first.
Apply the new species and spend any required item after the player accepts.
For a roster, pass a stable individual identifier to `idOf` so two members can
share a species. `Roster.add` fills the team then the reserve. `move` checks the
destination and validates the whole future team before changing either slot.
Pass `swap: true` for an occupied destination. A `validTeam` callback can require
at least one healthy member. Store both slot lists including their null gaps.

## Combat and simulation

Use `battleTargets` with the active arena, a side function and an eligibility
predicate. `TargetGroup.teammates` excludes the source, while `allies` includes it.
Supply a count and RNG for a sample without replacement.

Keep a `BattleEffects` instance per actor, side or field. Use `shift` for base stages,
`apply` for a temporary modifier or status, and `value` when resolving a stat.
A shared channel makes statuses mutually exclusive. Calling `tick` returns expired
IDs. The game decides when to tick, what an ailment does and which messages to show.

`BattleSimulation.rank` resolves every candidate on independent copies with
matching trial seeds. Supply a deep copy for mutable state, including `effects.copy()`.
For multiple turns, provide `nextAction` and `finished`. Higher evaluation scores win.
The [executable example](../tool/simulate.dart) uses immutable records and its own
turn formula. From the package root, run either mode below.

```sh
dart tool/simulate.dart 10000
dart compile exe tool/simulate.dart -o build/simulate
build/simulate 10000
```

## Quests, shops and rewards

```dart
final bag = Economy<String>(
  InventoryRules(capacity: (_) => 20),
  balances: {'coins': 60, 'tokens': 2},
);
final shop = Shop<String>([
  ShopOffer(7, stock: 5, buy: (n) => {'coins': n * 10, 'tokens': n}),
]);
final quests = QuestLog<bool, int>([
  Quest('garden', reward: 7, steps: [
    QuestStep('plant', target: 3),
    QuestStep('water', when: (raining) => !raining),
  ]),
]);

void finishInRain() {
  quests.start('garden', true);
  quests.record('garden', 'plant', true, amount: 3);
  quests.claim('garden', (item) => bag.change(items: {item: 1}));
}
```

A quest's `requires` lists other claimed quests. Conditions are evaluated when
entering a step. Keep `quests.toJson()` in your `SaveCodec` payload, then restore
with `quests.restore(payload['quests'])` after rebuilding definitions. Objective IDs
must remain stable. An invalid restore leaves progress intact. A reward callback
returns false if it cannot grant the whole reward. The player may then try again.

A price callback quotes the whole quantity and may use a discount, the time or
the current stock. Show `shop.quote(7, quantity: 2)` to the player. Pass the
accepted quote to `shop.trade(bag, quote)` to recheck price, stock, balances and
item limits atomically. Use `sale: true` for a sale to a merchant with a sell price.
For a consumable, `bag.use(item, target, effect)` expects a pure transformation
returning the updated target, or null to leave both target and inventory intact.

## Menus

Keep `PagedMenu<T>` and `QuantitySelector` outside the widget tree to retain the
selection. Import `ui.dart` for `GameMenu`, `QuantityPicker` and `GameTransition`.
Give each screen a stable `screen` ID. The outgoing screen loses focus and pointer
input during the fade. Reduced motion is respected.

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Navigate | Arrow keys | D-pad mapped to arrow keys |
| Page or large increment | Page Up / Page Down | Left / right shoulder |
| Accept | Enter / Space | A |
| Cancel | Escape | B |

Buttons also accept taps. If the platform supplies raw controller events, map
them to a broadcast `Stream<MenuAction>` and pass it as `actions`. For sticks,
feed normalized axes to `MenuStick.sample` and emit its non-null results.
The host supplies the hardware adapter.
