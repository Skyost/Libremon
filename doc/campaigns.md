# Campaigns and balance reports

The [Valley example](../tool/valley.json) contains three species, two battles and a gate. Start in the package directory after resolving dependencies with Flutter. The simulation itself runs on the Dart VM.

```sh
dart tool/campaign.dart tool/valley.json 10000
```

The second argument selects the number of journeys. The command reads the scenario in the file, starts the first run with seed 42 and prints a JSON report. Use `package:libremon/adventure.dart` for the catalogue and simulator, or `package:libremon/core.dart` for all the rules below.

## Catalogue version 1

Call `AdventureCatalog.decode` for a JSON string or `AdventureCatalog.fromJson` for a decoded map. Each of the four arrays below is required. Each row has a unique nonempty string `id` in its own array. Rows may point to entries declared later. Invalid references, duplicate IDs and invalid ranges throw `FormatException` before a journey starts.

| Array | Required fields besides the ID | Optional fields |
| --- | --- | --- |
| `skills` | Nonnegative integer `power` | |
| `items` | Nonnegative integer `price` | |
| `species` | Positive `health` and nonempty array `skills` of skill IDs | `evolutions` in evaluation order |
| `sites` | | Directed `exits`, item IDs in `requires` and `grants`, item ID `purchase`, nonnegative `reward` and `encounters` |

An evolution names its destination with `to`. Every supplied condition must hold. `level` is the minimum level, `item` is the purchase on this visit, `site` is the location and `ally` must appear in the supplied party. The first matching rule wins. More elaborate games can use `Condition` and `EvolutionTable` directly.

Each encounter names a `species` with positive `weight` and minimum level `min`. The optional upper level `max` is inclusive. An optional `start` and `end` restrict the hours, including windows across midnight. The end hour is excluded. `weather` uses the enum name and `event` is a caller-provided event key. Only the highest eligible `priority` participates in the weighted draw. One eligible table produces one encounter per visit.

## Route checks and combat

The CLI reads `scenario.path`, `starter`, `level` and `hour`. The library accepts these values directly and exposes additional options for seed, initial funds, keys, party and encounter context.

`catalog.reachable(start)` computes the closure of a graph with shared persistent keys. It retries locked exits after discovering new grants. This static check ignores money and combat and assumes that previously explored branches remain accessible. Supply a concrete itinerary to check directed travel and purchases in order.

```dart
final catalog = AdventureCatalog.decode(source);
final report = AdventureSimulator(catalog).simulate(
  starter: (species: 'bud', level: 5),
  path: ['camp', 'orchard', 'pass'],
  context: EncounterContext(hour: 11),
  seed: 42,
  runs: 10000,
);
```

Each run starts with fresh funds, key ownership and a random stream seeded by the base seed plus the run index. Entry checks precede payment. Purchases are consumed on entry and remain charged after defeat. A victory advances the supplied number of levels. The engine then evaluates one evolution, grants persistent keys and pays each site's reward once per run.

The reference duel starts at full health each visit, uses the strongest skill by power, attacks first with the player and grants one level per win. Supply `battle: myResolver` to `AdventureSimulator` to substitute a game-specific duel. The callback receives the catalogue, hero, opponent and seeded `Random` and returns `(won: bool, turns: int, levels: int)`. Keep mutable battle state local to the callback.

## Reading the report

| Measure | Denominator or unit |
| --- | --- |
| `completionRate` | Completed journeys divided by attempts |
| `winRate`, `meanTurns` | Victories or total turns divided by battles |
| `frequency` | Encounters with each species divided by all encounters |
| `failureRate` | Journeys stopped at a site divided by visits to that site, including revisits |
| `netReturn` | Income minus spending, divided by attempts |
| `finishes` | Counts by final species and level, including interrupted runs |

`visits`, `stopped`, `encounters`, `wins`, `battles`, `income` and `spent` retain the underlying counts. Compare reports with the same resolver, content, itinerary and seeds.

## Rules available separately

- `encounters.dart` provides `CaptureTrial`, `CaptureTiming` and `RoamingGraph`. Keep health, ownership, ailments and the current node in the game save. Movement and release eligibility take this state as input.
- `progression.dart` provides `Bestiary`, `SpeciesIndex`, training, affinity, skill replacement, compatibility scoring, potential inheritance and ordered incubation. The game selects the offspring species and any exceptional rules.
- `events.dart` provides `StepSequence` and `StepCounter`. Return true from an effect that takes control of the current step.
- `time.dart` separates local `WeeklyWindow` checks from the absolute minutes tracked by `OfflineClock`. Save the last accepted minute to avoid counting the same offline time twice.
- `activities.dart` provides `Crop`, `TournamentEntry`, `TournamentStreak`, `SeriesRewards`, `Decoration`, `PhotoComposition` and `Gallery`. Supply the game's growth rates, team rules, editing canvas and subject snapshot function.
- `persistence.dart` runs one migration per source version before validating named domains. `SaveSlot.recover` checks primary and backup in isolation through the supplied callback. Seed `SaveArchive.verified` with the accepted save. Its queued writes finish the backup before replacing the primary. Await each future to surface storage errors. `SaveStore` ties both together over a key-value store such as shared preferences: `load` falls back to `key.backup` when the primary save is unreadable or rejected by your check, `recovered` tells whether it did, and `save` queues the write. `FieldCollision.resumeCell` moves a restored character off a cell that a new obstacle now covers, and away from doors with `avoid`.
