# Battles

Libremon does not define creatures, techniques or damage formulas. It provides the machinery
that keeps a battle deterministic, explainable and replayable.

## Reaction engine

`ReactionEngine<E>` resolves events and their chained reactions in causal order. Listeners
receive each event with a frame through which they queue reactions. Reactions run depth-first
once all listeners have seen the event, so "faint" always follows the "hurt" that caused it.

```dart
sealed class Clash {}
class Hurt extends Clash { Hurt(this.target, this.amount); final Creature target; final int amount; }
class Faint extends Clash { Faint(this.target); final Creature target; }

final engine = ReactionEngine<Clash>();
engine.listen((event, frame) {
  if (event case Hurt(:final target, :final amount)) {
    target.health -= amount;
    if (target.health <= 0) frame.react(Faint(target));
  }
});
engine.emit(Hurt(wild, 12));
```

- Each event receives an `id` and the `cause` that triggered it; `observe` sees them all.
- `onSettled` is called once an event and all its reactions are resolved.
- `maxDepth` and `maxSteps` stop runaway chains with an error.

### Typed rules

Use `ReactionRules<E, C>` to share a set of rules across battles. Each engine gets a
snapshot of the subscriptions in registration order. A handler sees the resolved event
before its queued children run. Install a new set when the game changes rules.

The following examples use illustrative `Creature`, `Hurt` and `Faint` classes.

```dart
final typed = ReactionEngine<Clash>();
final rules = ReactionRules<Clash, ReactionFrame<Clash>>();
rules.on<Hurt>((hit, frame) => frame.react(Faint(hit.target)),
    when: (hit) => hit.target.fainted);
final detach = rules.install(typed, (frame) => frame);
final hit = Hurt(wild, 12, 1.0);
typed.run(hit, (_) {
  wild.health = HealthChange.damage(wild.health, hit.amount).after;
});
detach();
```

Games with named phases can filter on the phase in `when`. For a decision that must
remain valid until a child runs, use `frame.reactWhen` to check again at dispatch.

## Positions and replacements

`BattleArena<F, M>` separates a temporary fighter from its permanent roster member.
With `[2, 2]`, slots 0 and 1 belong to the first side, 2 and 3 to the second.
Use `overrides` for a guest with a private roster. An action can check `occupies`
before executing. A technique aimed at a position can read the new occupant from
`active` even if the original defender left.

```dart
final arena = BattleArena<Creature, Creature>(
  [2, 2],
  member: (creature) => creature,
  available: (m) => m.health > 0,
);
arena.rosters[0].addAll(team);
arena.enter(0, team.first);
final incoming = arena.replacements({0: 1});
for (final entry in incoming.entries) {
  arena.enter(entry.key, entry.value);
}
```

Validate all roster indices in one call before changing a slot. Active, unavailable and
duplicate members cause validation to fail. Run entry effects after the entire batch.

### Choosing targets

Use `battleTargets` with the active arena, a side function and an eligibility
predicate. `TargetGroup.teammates` excludes the source, while `allies` includes it.
Supply a count and RNG for a sample without replacement.

## Resolving an attack

`battleTargets` selects a group. For one target, `resolveTarget` tries an eligible
redirector, then the preferred target, then a fallback. Only a choice between several
fallbacks draws a random number. A game can allow explicit targeting of allies while
restricting automatic retargeting to enemies.

Iterate `strikeSequence` lazily. Resolve a strike and its reactions in the loop body.
The next iteration checks the source, target and repeat accuracy again. Set
`requireSourceOnFirst: false` for an already launched area attack that must still
reach the next target after retaliation.

`DamagePipeline` keeps each adjustment separate. The game specifies the base amount,
rounding, modifiers and their order. A trace is optional.

```dart
final steps = <DamageStep>[];
final damage = DamagePipeline(11, trace: steps)
  ..scale('split', 1, denominator: 2)
  ..scale('critical', 2);
assert(damage.value == 10); // 11 → 5 → 10
final change = HealthChange.damage(defender.health, damage.value);
change.resolve(
  write: (hp) => defender.health = hp,
  onDefeat: () => typed.emit(Faint(defender)),
);
```

`HealthChange.resolve` skips unchanged health. Supply `scope` to wrap both the
write and any defeat reaction in one parent event. Healing respects the maximum
and only revives a defeated combatant when `revive` is enabled.

## Displaying battle events

Attach `BattleProjection` to a reaction observer with
`engine.observe((r) => view.accept(r.event))`. The game maps events to an action
reset, an animation start, a successful impact slot or a message payload.
Subclass `ImpactTrace` for move-specific metadata. Use `snapshot()` when
recording the result so later impacts cannot change it. Message payloads can
hold translation keys and substitutions until the UI renders them.

## Replayable randomness

`RecordingRandom` wraps a `Random` and records every draw. `ReplayRandom` returns the
recorded draws in order and throws `ReplayMismatch` when the code asks for something else.

## Battle journal

`BattleJournal` records everything in one ordered stream: commands, events with their cause,
random draws, state changes and checkpoints. A replay re-executes the commands and compares
each row it produces with the recording. It never copies recorded health or damage, so a
change in the rules is caught at the first diverging row, with the path of the difference.

```dart
final journal = BattleJournal({'ally': ally.toJson(), 'wild': wild.toJson()});
final random = journal.random(Random());
journal.attach(engine,
    encode: (event) => event.toJson(),
    snapshot: () => {'allyHp': ally.health, 'wildHp': wild.health});

// For each decision:
journal.command({'technique': 'gust'});
runTurn(random);
journal.checkpoint(turn, state.toJson());

save(jsonEncode(journal.toJson()));
```

Replaying:

```dart
BattleJournal.replay(
  jsonDecode(saved),
  setup: (journal) => battle = Battle.fromJson(journal.initial, journal),
  execute: (command) => battle.runCommand(command),
);
```

A divergence throws `JournalDivergence` with the row index and a path such as `row.after`.
Use it in tests to make sure a balance change only alters the battles it should.

### Resuming from a journal

`reactWhen` checks a
queued effect at execution time. A skipped effect uses no event ID.
Use `causalRandom` with `cause: () => engine.current?.id` to attribute
draws to their events. If the game records the command inside its executor,
pass `executeRecordsCommand: true` during replay. The executor must advance
the journal on each invocation.

After a complete replay call `resumeRecording` on the new journal, then bind
a new random source for the continuation. Keep the original journal and
its random source untouched. Replaying a
prefix trades speed for a check of every transition on long histories.

## Battle films

A `BattleFilm` records what the battle screen shows, frame by frame: combatants, health,
message, strike in progress. Unlike a journal, it never runs the rules again, so it stays
valid when they change. Use it to keep and share memorable battles.

```dart
final film = BattleFilm<Frame>(metadata: {'place': 'meadow', 'date': '2026-12-22'});
film.record(Frame.of(battle)); // after each message
film.won = true;
save(jsonEncode(film.toJson((f) => f.toJson())));

final player = FilmPlayer(BattleFilm.fromJson(data, Frame.fromJson));
player.tick(dt); // or player.next() on a key press
draw(player.frame, previous: player.previous, age: player.age);
```

`limit` caps the number of frames. `fromJson` rejects a film as a whole when `decode` throws
a `FormatException`.

## Combat poses

`CombatPose` animates one combatant without knowing your rules. Each frame,
`observe` compares what the screen shows with the previous frame: lost
health starts a recoil whose strength grows with the damage, raised or
lowered stats start a change animation, a new status starts its own, and
reaching zero health starts the faint. `CombatStage` keeps one pose per slot,
withdraws a combatant that leaves while still standing and holds everything
during the opening.

```dart
final stage = CombatStage<Creature>(intro: .34);

CombatantState read(Creature c) =>
    (health: c.health, maxHealth: c.maxHealth, stages: c.stages, status: c.status);

// Every frame, after the rules ran:
for (final fainted in stage.sync(battle.active, read, power: shownTechnique?.power ?? 0)) {
  sounds.cry(fainted);
}
stage.tick(dt);

final pose = stage.slots[slot]!;
final offset = Offset(-pose.impact * 6, pose.faint * 40);
final opacity = 1 - pose.faint;
```

`impact`, `change`, `status`, `faint` and `recall` all run from 0 to 1, or
back to 0 for `impact`. `phase(elapsed, start, span)` is the helper they use.

## Strategy planner

`StrategyPlanner` chooses an action for a computer-controlled side. Every
option, an action and one of its targets, starts at a base score of 100,
and each strategy adds to it, takes from it or rules it out. Different
opponents combine different strategies, from careless to careful.

```dart
final careful = StrategyPlanner<Technique, Combatant, BattleView>([
  Strategy('no wasted status', (c, view) =>
      c.action.isStatus && c.target.status != null ? double.negativeInfinity : null),
  Strategy('super effective', (c, view) =>
      chart.multiplier(c.action.element, c.target.elements) > 1 ? 20 : null),
  Strategy('finish it', (c, view) => view.estimate(c) >= c.target.health ? 40 : null),
], tolerance: 5);

final pick = careful.choose(user.techniques, view.targetsOf, view, random);
```

Options within `tolerance` of the best are drawn at random, so the opponent
is not entirely predictable. `rank` returns every option with what each
strategy added, to explain or debug a decision. The planner only reads its
context: give it a copy or a read-only view of the battle. For decisions
that need looking ahead, combine it with `BattleSimulation`.

Use `scoreLayers(choices, view, eligible: ...)` when a replay depends on
applying a strategy to every slot before the next strategy starts.
The result preserves slot order and assigns negative infinity to forbidden
choices. `Strategy.running` receives the current score as a third argument
and returns a delta, just like an ordinary strategy.

Use `chooseByTarget` for a game that rolls a winning move per defender and then
chooses among the best defenders. The `prepare` callback runs immediately for each
competitive choice. This preserves the order of selection-time events and draws,
including draws for singleton groups. `chooseReserve` compares prospective replacements
by specialty, falling back to general strength if no candidate qualifies. Evaluate
each candidate against an isolated view of the field.

## Simulating turns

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

### Checkpoints

```dart
final search = BattleSimulation<List<int>, int>(
  copy: List.of,
  resolve: (s, action, rng) => s..add(action + rng.nextInt(4)),
  evaluate: (s) => s.last.toDouble(),
);
final point = search.checkpoint([2, 4]);
final scores = await search.rankFrom(point, [1, 3], trials: 8, seed: 7);
final branch = await point.restore();
```

Take checkpoints between commands. Supply a deep copier that preserves internal aliases. `SimulationCheckpoint.capture` also accepts an asynchronous copier. Every trial starts from the same private state and each candidate gets the same sequence of trial seeds. A checkpoint lives in memory. Keep the verified journal for durable replays. `BattleJournal.packHistory` freezes a completed recording prefix in a string so VM copies can share its bytes. Reading or exporting the journal reconstructs those rows.

## Turn order

`turnOrder(actions, priority: ..., speed: ..., random: ...)` sorts actions by priority, then
speed, and breaks ties randomly.

Use a `TurnQueue` when pending actions can change during the turn. Its input list
must be mutable. `prepare` shuffles once, calls `afterShuffle` for any per-actor
rolls, then orders the commands. `reorder` is stable and uses no random numbers.
`TurnRank` compares priority, speed bracket and speed. Negating the speed for
one bracket reverses only that bracket. For a duel, `precedes` draws a boolean
only when ranks tie.

`TurnPhases` takes a snapshot of the acting order. Use `global` for field effects,
`each` to process a phase for all actors, and `grouped` to complete several phases
for each actor before moving on. Supply the game's event dispatcher to wrap each
step. Keep separate `TurnEffects` timers on the field, sides, slots and individual
combatants. Advance them in their own phase so a pending heal stays on a slot
while an outgoing combatant takes its personal effects away.

## Statuses and lasting effects

Keep a `BattleEffects` instance per actor, side or field. Use `shift` for base stages,
`apply` for a temporary modifier or status, and `value` when resolving a stat.
A shared channel makes statuses mutually exclusive. Calling `tick` returns expired
IDs. The game decides when to tick, what an ailment does and which messages to show.

Own `TurnEffects` on the entity that should keep the timer. A field slot retains a delayed effect across a switch. Use `advance` once per key for phase-specific dispatch, or `endTurn` once for a whole collection. `BattleEffects.endTurn` separates due triggers from expired modifiers. Dispatch effects after ticking so newly scheduled actions start on the next turn.

## Type chart

```dart
final chart = TypeChart<Affinity>({
  (Affinity.flare, Affinity.bloom): 2,
  (Affinity.bloom, Affinity.flare): .5,
});
chart.against(Affinity.flare, Affinity.bloom); // 2
chart.effectiveness(Affinity.flare, [Affinity.bloom, Affinity.tide]); // product of multipliers
```

Pairs not listed are neutral. Link the same enum to visuals with an
[`ElementPalette`](effects.md#element-styles).
