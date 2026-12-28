# Dialogue and events

## Text reveal

`TextReveal` shows a message letter by letter, page by page. It pauses briefly after
sentences and clauses, and breaks pages so that abbreviations such as "Dr." never end a
page.

```dart
final reveal = TextReveal(linesPerPage: 2);
reveal.show('Welcome! The lamps come on at dusk.', rate: 36); // letters per second

// In the game loop:
reveal.tick(dt);

// When the player presses the confirm key:
if (!reveal.advance()) closeMessage(); // false once the last page is complete
```

The widget showing the text calls `reveal.layout(style, width)` in its build method, then
draws `visible` and, transparently, `hidden`, so words never jump between lines while they
appear. [`DialogueBox`](ui.md) does this for you. `cursor` blinks a prompt and `hasMore`
tells whether another page follows.

`frenchSpacing` inserts the non-breaking spaces of French typography, and
`withoutSpeakerLabel` removes a `NAME:` prefix that repeats the speaker.

## Dialogue scripts

`DialogueScript` pages through `(speaker, text)` lines and can attach a reward to a page.

```dart
DialogueScript<Item>([
  ('Keeper', 'Here, take this.'),
  ('Keeper', 'Use it wisely.'),
], rewards: {0: Item.lantern}).play((page, next) {
  showPage(page); // page.speaker, page.text, page.reward
  continueWith = next;
}, then: closeDialogue);
```

`splitQuestion` separates the last line of a text, to show it as a question with choices.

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

## Event routing

`EventRouter` picks the first rule matching a trigger and key, by priority, whose conditions
hold.

```dart
final router = EventRouter<GameState>([
  EventRule(
    'welcome',
    (Trigger.enter, 'town'),
    (state) => state.say('Welcome to town!'),
    when: {'first visit': (state) => !state.visited('town')},
  ),
]);

router.dispatch((Trigger.enter, 'town'), state);
```

`inspect` lists every candidate rule with the conditions that block it, which helps when an
event does not fire.

## Contacts

`ContactBook` handles messages from people the player met: phone calls,
letters, radio messages. Each `Contact` has messages tried in order; the
first whose condition, hours and chance allow it is delivered.

```dart
final book = ContactBook<GameState>([
  Contact('ana', [
    ContactMessage('ana.gift', once: true, condition: Condition((s) => s.badges >= 2)),
    ContactMessage('ana.news', trigger: MessageTrigger.incoming, chance: .4),
    ContactMessage('ana.late', hours: (22, 4)),
  ], reply: 'ana.hello', cooldown: 600),
], interval: 120, seed: save.seed);

book.meet('ana');
final answer = book.call('ana', state, hour: clock.hour);      // the player calls
final incoming = book.tick(dt, state, hour: clock.hour,        // someone calls
    available: !inBattle && !inCutscene);
if (incoming != null) showCall(l10n.pages(incoming.message));
```

Message ids work well as `Localizer` keys. Every `interval` seconds of play,
one known contact whose `cooldown` is over may call. The book has its own
random generator, saved by `toJson`, so calls never shift encounters or
battles, and a reloaded save makes the same draws.

An existing scheduler can use `chooseCaller` with `previous` and an
`eligible` filter. Use `match` for an incoming or outgoing script without
advancing the clock or substituting a fallback reply. A caller-supplied
`random` or `roll` lets a game reproduce its own event sequence. The game
then saves the state of that sequence itself.

## Localisation

Dart command-line tools can import `package:libremon/core.dart` to validate and
format catalogs with `Catalog`, `Message` and `Localizer`. Flutter games can
import `package:libremon/dialogue.dart` for the same types and `TextReveal`.

`Localizer` finds each message in the current language, then in its base
language (`fr` for `fr-CA`), then in the fallback language. Messages use a
small part of the ICU message format, which translation tools understand:

```json
{
  "keeper": {
    "name": "Gardienne",
    "welcome": ["Bienvenue, {player} !", "Les lanternes s'allument au crépuscule."],
    "rested": "{creature} a l'air reposé{gender, select, female {e} other {}}.",
    "coins": "{count, plural, =0 {Aucune pièce} one {# pièce} other {# pièces}}"
  }
}
```

- `{name}` inserts an argument. Enums show their name.
- `plural` chooses by count with the CLDR categories of the language, and `#`
  is the count. An exact branch such as `=0` wins over the categories.
- `select` chooses by value, for gender or any other variant, and falls back
  to `other`.
- A list makes several dialogue pages. Nested objects become keys joined
  with dots. `{{` and `}}` are literal braces.

```dart
final l10n = Localizer([
  Catalog.fromJson('en', await rootBundle.loadString('assets/i18n/en.json')),
  Catalog.fromJson('fr', await rootBundle.loadString('assets/i18n/fr.json')),
], locale: 'fr');

DialogueScript([
  for (final page in l10n.pages('keeper.welcome', {'player': name})) (l10n('keeper.name'), page),
]).play(show);
```

French messages go through `frenchSpacing`, which places non-breaking spaces
before `!`, `?`, `:` and `;`. Other languages can add their own final touches
through `finishers`. Plural rules for English, French, German, Spanish,
Italian, Portuguese, Polish, Russian, Ukrainian, Japanese, Chinese and Korean
are built in; pass others through `pluralRules`. A key missing everywhere
shows as `[key]`, or as what `onMissing` returns. `Catalog.validate` lists the
messages with syntax errors, and `Localizer.missing` lists the keys a
translation still lacks.
