# Creatures and party

## Encounters

`EncounterSteps` rolls step-based encounters. It waits `grace` steps after entering an area,
guarantees an encounter after `guidedAfter` eligible steps when you need one, and can favour
an encounter when the player reverses direction.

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

## Experience

```dart
final next = growth(level: 12, xp: 40, gained: 300, threshold: (level) => level * level * level);
// next.level, next.xp
```

`threshold(level)` is the total experience needed to reach a level, so any curve works.

## Evolution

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

## Party and storage

`Roster` holds a team and a reserve. Pass a stable individual identifier to `idOf` so two members can
share a species. `Roster.add` fills the team then the reserve. `move` checks the
destination and validates the whole future team before changing either slot.
Pass `swap: true` for an occupied destination. A `validTeam` callback can require
at least one healthy member. Store both slot lists including their null gaps.

### Restricting the party

`PartyRestriction.enter` checks eligibility and saves the inactive party and indices. Call `restore` with the active members in selection order. The selected members keep their progress. Persist the partition if a save can occur during the activity.
