# Game state

## Time

- `GameClock` counts play time while the game is active and gives calendar days.
- `WorldTime` runs an accelerated day cycle: `hour`, `daylight`, `night` and `advanceWorld`.
- `DailyMarker` grants once-a-day rewards, stored as flags in your save.
- `Ambience` extends `WorldTime` with the `Weather` (`clear`, `mist`, `rain`, `snow` and
  `autumn`), the `TextSpeed`, the visual settings and the derived light levels `sun`, `day` and
  `twilight`. It serialises with `toJson` and `restore`.

```dart
final ambience = Ambience(secondsPerHour: 60)..hour = 8;
// Each frame:
ambience.advanceWorld(dt, active: !paused, setHour: (h) => ambience.hour = h);
```

## Settings

`GameSettings` holds the player's preferences: language, music and sound toggles and volumes,
text speed and the visual settings of an `Ambience`. Every change is written at once to a
`SettingsStore`, and corrupted values fall back to the defaults.

```dart
class PreferencesStore implements SettingsStore {
  PreferencesStore(this.prefs); // from package:shared_preferences
  final SharedPreferences prefs;
  @override
  String? read(String key) => prefs.getString(key);
  @override
  void write(String key, String value) => prefs.setString(key, value);
}

final settings = GameSettings(PreferencesStore(prefs), ambience);
settings.update((s) => s.music = false);
settings.toggle(VisualEffect.bloom, false);
settings.addListener(() => music.enabled = settings.music);
```

Keep your own options in `extra`. `MemorySettingsStore` serves tests.

## Saves

`SaveCodec` wraps your data in a versioned JSON envelope, and `SaveSlot` keeps the last good
save: a corrupted candidate is rejected without losing it.

```dart
final slot = SaveSlot(const SaveCodec(3), write: (text) => file.writeAsStringSync(text));
slot.commit(state.toJson());
```

## Inventory

`InventoryRules` plans purchases, sales and changes of several items at once against stack
capacities and the wallet limit. `plan` returns a `Receipt` with the new money and stacks, or
null when the change is impossible, so nothing is applied halfway.

## Progression

```dart
final next = growth(level: 12, xp: 40, gained: 300, threshold: (level) => level * level * level);
// next.level, next.xp
```

`threshold(level)` is the total experience needed to reach a level, so any curve works.

## Encounters

`EncounterSteps` rolls step-based encounters. It waits `grace` steps after entering an area,
guarantees an encounter after `guidedAfter` eligible steps when you need one, and can favour
an encounter when the player reverses direction.

## Input

`DirectionBuffer` keeps the last pressed direction among those held, and turns in place on a
short tap instead of stepping.

```dart
input.press(Facing.up, facing: facing);  // on key down
input.held.remove(Facing.up);            // on key up
input.advance(dt);
final move = input.consume(facing);      // (direction, turnOnly) or null
```

## Activities

- `TilePuzzle` is a picture cut into a square grid, shuffled and rotated. `select` picks a piece
  up and swaps it, `rotate` turns it, `solved` tells when every piece is home.
- `sharedRank`, `podiumOrder` and `SeriesRewards` rank the results of contests.
