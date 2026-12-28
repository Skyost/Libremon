# Interface

The widgets only depend on `package:flutter/widgets.dart`, so they fit any design system.

## Dialogue box

`DialogueBox` shows a [`TextReveal`](dialogue.md#text-reveal) and advances it on tap.

```dart
DialogueBox(
  reveal: reveal,
  speaker: page.speaker,
  onAdvance: advanceDialogue,
  style: const TextStyle(color: Color(0xff303445), fontSize: 19, height: 1.3),
)
```

Customise `decoration`, `padding` and `prompt`, the indicator shown once a page is complete.
`prompt` receives the blinking frame from `TextReveal.cursor`.

## Pixel-art frames

`FramePainter` paints a window from a sheet of 3 × 3 tiles: corners, edges and centre. Edges
are repeated rather than stretched, so their motifs stay intact at any size. Stack several
frames vertically in the sheet for an animated border, and pick one with `frame`.

```dart
CustomPaint(
  painter: FramePainter(windowSheet, tile: 8, scale: 3, fill: const Color(0xfffcfbe6)),
  child: content,
)
```

## Gauges

`Gauge` slides smoothly to a ratio with a bevelled fill. A non-zero value always shows a
sliver. Without a colour, it uses `healthColor`: green, amber below half and red below a
fifth.

```dart
Gauge(creature.health / creature.maxHealth, height: 14)
Gauge(xp / next, color: const Color(0xff4aabea), height: 8)
```

`PlatePainter` draws a slanted plate behind a combatant's name and gauges. Set `mirrored` for
the side facing the other way, and `layers` to restyle it.

## Screen stack

`ScreenStack` keeps the screens opened on top of the field, such as a menu,
the team or a summary, and the cursor of each one. Going back returns to the
item the player had chosen. The root, usually the field, never closes.

```dart
enum Screen { field, menu, team, summary }

final screens = ScreenStack(Screen.field, onChange: (from, to) {
  if (from == Screen.field) sounds.play('open');
  if (to == Screen.field) save();
});

screens.push(Screen.menu);
screens.navigate(1, menuItems.length); // down, wrapping around
screens.push(Screen.team);
screens.pop();                         // back to the menu, same item
screens.popToRoot();
```

It is a `ChangeNotifier`, so a `ListenableBuilder` can rebuild the overlay.
Pair it with `GameMenu` and `PagedMenu`, which handle the keys, pages and
gamepads of each screen.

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

### Tabs and grids

`TabMenu.refresh` applies every filter before grouping and sorting. Each tab keeps its own cursor. `reorder` retains the selected item by default. `MenuGrid` traverses a fixed grid of pages with horizontal wrapping.

## Pulsing prompt

`PulsingPrompt` fades its child in and out, by default between 68 % and
100 % opacity over a second, for prompts such as "Press Enter".

## Location banner

`LocationBanner` slides in with the name of a new place, holds it, then slides
out. It replays whenever `place` changes; pass `announce: false` to skip it, for
example when stepping straight back into the previous map. With `hold: null` it
stays until the next place. It runs on one animation, without timers.

```dart
Stack(children: [
  field,
  Align(
    alignment: const Alignment(0, -.85),
    child: LocationBanner(
      place: map.id,
      announce: map.id != previousMap,
      child: PlaceTitle(map.name),
    ),
  ),
]);
```

## World map

`AtlasView` draws a `RegionalAtlas`: roads, places, the player and
the selection. Places one can travel to stand out. Arrow keys move the selection
to the best place in that direction, and a tap selects a place; Enter, Space or a
second tap confirm it. Saved `MapMarkers` appear through `markerBuilder`. Places
and roads use the same grid units as the atlas bounds, and the grid is scaled to
fit. Paint the land in `background`, which receives the size of a unit.

```dart
AtlasView<Place>(
  atlas: atlas,
  selected: selected,
  here: current,
  columns: 40,
  rows: 24,
  roads: [for (final r in region.roads) r.points],
  marker: (p) => markers[p.id],
  markerBuilder: (context, symbol) => Icon(pinIcons[symbol], size: 14),
  background: (context, unit) => CustomPaint(painter: LandPainter(unit)),
  onSelect: (p) => setState(() => selected = p),
  onConfirm: travel,
)
```

Build the atlas when opening the map and again when unlocks change. `visible`
controls discovery and `travelOnly` additionally filters by `canTravel`. Handle an
empty `spots` list before choosing a selection. Use stable place IDs and a unique
`MapMarkers.prefix` per region.
