import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/core.dart';

class _Pot extends Crop {
  @override
  int get duration => 30;
  @override
  int get drain => 40;
  @override
  int get lifespan => 2;
}

class _Sticker extends Decoration<int> {
  _Sticker() : super(7, 0, 0, behind: true);
  @override
  int get w => 2;
  @override
  int get h => 3;
  @override
  int get canvasWidth => 7;
  @override
  int get canvasHeight => 9;
}

void main() {
  test('Certain and impossible catches do not advance the random stream', () {
    final rng = Random(32);
    expect(CaptureTrial.health(health: 1, maximum: 10, rate: 900).roll(rng), (caught: true, shakes: 0));
    expect(CaptureTrial(0).roll(rng), (caught: false, shakes: 0));
    expect(rng.nextInt(99), Random(32).nextInt(99));
    final trial = CaptureTrial(1, range: 2, checks: 2);
    expect(trial.probability, .25);
    final flight = CaptureTiming(2, false);
    flight.age = flight.close;
    expect(flight.visibility, 0);
    flight.age = flight.duration;
    expect(flight.visibility, 1);
    expect(() => CaptureTrial(3, range: 2), throwsArgumentError);
  });

  test('Collection, form tracking and cyclic evolution families', () {
    final b = Bestiary<String>();
    expect(b.record('a', variant: 2), isTrue);
    expect(b.record('a', acquired: true, variant: 1), isTrue);
    expect(b.record('a', acquired: true), isFalse);
    b.record('b');
    expect(b.variants['a'], {1, 2});
    expect(b.query(['c', 'a', 'b'], filter: Discovery.wanted), ['b']);
    expect(b.query(['b', 'a'], compare: (_, _) => 0, tieBreak: (a, b) => a.compareTo(b)), ['a', 'b']);
    final index = SpeciesIndex<String, int>()
      ..evolution('b', 'c')
      ..evolution('a', 'c')
      ..evolution('c', 'a')
      ..habitat('b', 42);
    expect(index.family('a'), {'a', 'b', 'c'});
    expect(index.entries['b'], {42});
    b.clear();
    expect(b.variants, isEmpty);
  });

  test('Independent training caps, move replacement, nature and affinity', () {
    final values = [2, 2, 2];
    expect(trainAttributes(values, [4, 2, 1], perStat: 4, total: 9), 3);
    expect(values, [4, 3, 2]);
    expect(temperamentBias(1, 0), 1);
    expect(temperamentBias(1, 1), -1);
    expect(trainedStat(base: 50, potential: 10, effort: 40, level: 50, bias: 1), 71);
    expect(adjustAffinity(254, 2, numerator: 3), 255);
    final skills = ['a', 'b'];
    expect(learnSkill(skills, 'c', capacity: 2), 'a');
    learnSkill(skills, 'b', capacity: 2);
    expect(skills, ['b', 'c']);
  });

  test('Passive effects stop in priority order, expiring only once', () {
    final counter = StepCounter(2);
    final seq = StepSequence<List<int>>([
      (out) {
        out.add(1);
        return counter.expire();
      },
      (out) {
        out.add(2);
        return false;
      },
    ]);
    final out = <int>[];
    expect(seq.run(out), isFalse);
    expect(seq.run(out), isTrue);
    expect(seq.run(out), isFalse);
    expect(out, [1, 2, 1, 1, 2]);
    expect(counter.advance(1), isTrue);
    expect(counter.value, 0);
  });

  test('Inheritance reserves one unique slot and incubation stops on a hatch', () {
    expect(breedingScore(first: [1], second: [2], femaleA: true, femaleB: false, related: false, sameOwner: true), 0);
    expect(breedingScore(first: [1], second: [2], femaleA: null, femaleB: false, related: false, sameOwner: true, universalA: true), 20);
    final List<int> inherited = inheritPotential(
      Random(7),
      [
        [10, 11, 12],
        [13, 14, 15],
      ],
      count: 2,
      range: 1,
      forced: {1: 2},
    );
    expect(inherited.last, 15);
    expect(inherited.where((n) => n > 0), hasLength(2));
    final eggs = [1, 0, 3];
    expect(incubate([0, 1, 2], remaining: (i) => eggs[i], update: (i, n) => eggs[i] = n), 1);
    expect(eggs, [0, 0, 3]);
  });

  test('Roamers stay in their region, fall back on dead ends and respect ownership', () {
    const graph = RoamingGraph<int>({
      1: [2],
      2: [],
      3: [],
    });
    expect(graph.move(Random(1), 1, allowed: (n) => n != 2), 3);
    expect(graph.move(Random(1), 2, allowed: (_) => false), 2);
    expect(graph.canRelease(unlocked: true, captured: true, active: false, revive: true), isFalse);
    expect(graph.canRelease(unlocked: true, captured: false, active: false, revive: true), isTrue);
  });

  test('Overnight on Sunday, real time reversal and renewals', () {
    const window = WeeklyWindow(days: {7}, start: 22, end: 2);
    expect(window.contains(1, 1), isTrue);
    expect(window.contains(1, 2), isFalse);
    expect(window.contains(7, 1), isFalse);
    final clock = OfflineClock();
    expect(clock.advance(DateTime.utc(2025, 2, 1, 12)), 0);
    expect(clock.advance(DateTime.utc(2025, 2, 1, 11)), 0);
    expect(clock.advance(DateTime.utc(2025, 2, 1, 13)), 60);
    expect(renewals(17, 2, period: 7), 2);
  });

  test('Drying carries across stages, harvest, regrowth and expiry', () {
    final pot = _Pot()..sow();
    pot.advance(40);
    pot.water();
    pot.advance(20);
    expect(pot.moisture, 60);
    pot.advance(60);
    expect(pot.ripe, isTrue);
    expect(pot.harvest(2), 10);
    expect(pot.advance(120), isTrue);
    expect(pot.stage, 2);
    expect(pot.advance(210), isFalse);
  });

  test('Migrations are ordered, domain failures do not replace the valid save', () {
    final codec = SaveCodec(
      3,
      migrations: {
        1: (m) => {'points': m['old']},
        2: (m) => {...m, 'team': <int>[]},
      },
      validators: {
        'party': (m) {
          if (m['team'] is! List<Object?>) {
            throw const FormatException('bad roster');
          }
        },
      },
    );
    final Map<String, dynamic> data = codec.decode('{"version":1,"old":5}');
    expect(data, {'version': 3, 'points': 5, 'team': []});
    final slot = SaveSlot(codec);
    const good = '{"version":3,"team":[]}';
    expect(slot.recover('{"version":3}', good, codec.decode), isTrue);
    expect(() => slot.recover('x', '{}', codec.decode), throwsFormatException);
    expect(slot.raw, good);
    expect(() => slot.commit({'team': false}), throwsFormatException);
    expect(slot.raw, good);
  });

  test('A failed backup prevents a write and queued commits recover in order', () async {
    final log = <String>[];
    var failed = true;
    final archive = SaveArchive(
      (s) async {
        log.add('save $s');
      },
      (s) async {
        if (failed) {
          failed = false;
          throw StateError('disk');
        }
        log.add('copy $s');
      },
      verified: 'old',
    );
    await expectLater(archive.store('lost'), throwsStateError);
    await Future.wait([archive.store('first'), archive.store('second')]);
    expect(log, ['copy old', 'save first', 'copy first', 'save second']);
    expect(archive.verified, 'second');
  });

  test('Tournament picks respect equipment and group limits and records survive reset', () {
    final rules = TournamentEntry<int>(size: 2, group: (n) => n ~/ 10, equipment: (n) => n % 10);
    expect(rules.canEnter([11, 12]), isFalse);
    expect(rules.canEnter([11, 21]), isFalse);
    expect(rules.choices([11, 12, 21, 22], [11]), [22]);
    final streak = TournamentStreak()
      ..win()
      ..win();
    expect(streak.commit(2), isTrue);
    streak.reset();
    expect(streak.best, 2);
    expect(streak.wins, 0);
  });

  test('Decoration bounds, layer serialization and immutable photo subjects', () {
    final sticker = _Sticker()..shift(20, 30);
    expect(sticker.toJson(), [7, 5, 6, true]);
    expect(sticker.fits, isTrue);
    expect(sticker.contains(7, 6), isFalse);
    expect(boundToDisc(6, 8, 5), const Point<int>(3, 4));
    const PhotoComposition<int> composition = PhotoComposition([1]);
    final subject = [9];
    final List<List<int>> photo = composition.capture([
      subject,
      [4],
    ], (s) => [...s]);
    subject.clear();
    expect(photo.single, [9]);
    final gallery = Gallery<int>(2)..restore([1, 2]);
    expect(gallery.add(3), isFalse);
    expect(() => gallery.restore([5, 6, 7]), throwsFormatException);
    expect(gallery.next(0, -1), 1);
    expect(gallery.items, [1, 2]);
  });

  final String source = File('tool/valley.json').readAsStringSync();
  test('Declarative references, invalid level ranges and duplicate IDs', () {
    for (final String broken in [
      source.replaceFirst('"to": "bloom"', '"to": "absent"'),
      source.replaceFirst('"id": "potion"', '"id": "pass"'),
      source.replaceFirst('"id": "gust"', '"id": "wrong"'),
      source.replaceFirst('"species": "cub"', '"species": "unknown"'),
      source.replaceFirst('"max": 6', '"max": 3'),
      source.replaceFirst('"item": "potion"', '"item": "unknown"'),
    ]) {
      expect(() => AdventureCatalog.decode(broken), throwsFormatException);
    }
  });

  test('A new key unlocks a previously considered exit, including cycles', () {
    final Map<String, Object?> rows = jsonDecode(source) as Map<String, Object?>;
    rows['sites'] = [
      {
        'id': 'a',
        'exits': ['c', 'b'],
      },
      {
        'id': 'b',
        'grants': ['pass'],
        'exits': ['a'],
      },
      {
        'id': 'c',
        'requires': ['pass'],
      },
      {'id': 'x'},
    ];
    final catalog = AdventureCatalog.fromJson(rows);
    expect(catalog.reachable('a'), {'a', 'b', 'c'});
    final BalanceReport report = AdventureSimulator(catalog).simulate(path: ['a', 'c'], starter: (species: 'bud', level: 5), context: EncounterContext(hour: 8));
    expect(report.stopped, {'c': 1});
    expect(report.battles, 0);
    expect(report.winRate, 0);
  });

  test('Seeded progression, encounter frequencies and campaign economy', () {
    final catalog = AdventureCatalog.decode(source);
    final sim = AdventureSimulator(catalog);
    BalanceReport run() => sim.simulate(path: ['camp', 'orchard', 'pass'], starter: (species: 'bud', level: 5), context: EncounterContext(hour: 11), seed: 42, runs: 100);
    final BalanceReport report = run();
    expect(report.toJson(), run().toJson());
    expect(report.finishes.keys.any((h) => h.species == 'bloom'), isTrue);
    expect(report.spent, 800);
    expect(report.encounters.values.reduce((a, b) => a + b), report.battles);
    expect(report.completed + report.stopped.values.reduce((a, b) => a + b), 100);
    expect(jsonEncode(report.toJson()), isNotEmpty);
  });
}
