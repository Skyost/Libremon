# Game state

See also [Creatures and party](creatures.md) and [Items, shops and quests](economy.md).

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

### Calendar events

`EventSchedule` combines civil `WeeklyWindow` periods with optional absolute opening and expiry instants. Expiry is exclusive. `left` previews the quota. Call `claim` with fresh time after the last prompt. Persist the supplied flags and keep each schedule ID unique. An overnight window charges the opening date.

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

## Input

`DirectionBuffer` keeps the last pressed direction among those held, and turns in place on a
short tap instead of stepping.

```dart
input.press(Facing.up, facing: facing);  // on key down
input.held.remove(Facing.up);            // on key up
input.advance(dt);
final move = input.consume(facing);      // (direction, turnOnly) or null
```

Call `advance` and `consume` on every frame. After a turn, `consume` returns null until `turnDelay`
seconds have passed since the press, then starts walking if the key is still held.

## Activities

- `TilePuzzle` is a picture cut into a square grid, shuffled and rotated. `select` picks a piece
  up and swaps it, `rotate` turns it, `solved` tells when every piece is home.
- `sharedRank`, `podiumOrder` and `SeriesRewards` rank the results of contests.

### Timed activities

`ActivitySession` counts optional resources and tracks the deadline. Check `reason` at a safe boundary, such as the end of a battle. The first successful `close` restores the host state once. Keep the saved start time even when the game was closed.

`ReflexWindow.at` accepts input from the cue up to, but excluding, the
deadline. Empty encounters skip the delay draw.
