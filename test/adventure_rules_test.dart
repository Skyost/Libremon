import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/battle.dart';
import 'package:libremon/economy.dart';
import 'package:libremon/encounters.dart';
import 'package:libremon/persistence.dart';
import 'package:libremon/progression.dart';
import 'package:libremon/quests.dart';
import 'package:libremon/roster.dart';

typedef Facts = EvolutionFacts<String>;

enum Currency { coins, stars }

void main() {
  group('Local encounter tables', () {
    final table = EncounterTable<String>([
      EncounterSlot('sun', weight: 3, minLevel: 3, maxLevel: 6, when: (c) => c.during(4, 20)),
      EncounterSlot('night', weight: 1, minLevel: 7, when: (c) => c.during(20, 4)),
      EncounterSlot(
        'rain',
        priority: 1,
        weight: 1,
        minLevel: 9,
        when: (c) => c.weather == Weather.rain,
      ),
      EncounterSlot(
        'winter',
        priority: 2,
        weight: 1,
        minLevel: 10,
        when: (c) => c.method == 'fish' && c.events.contains('frost'),
      ),
    ]);
    test('Midnight, weather and temporary override boundaries', () {
      String draw(
        double hour, {
        Weather weather = Weather.clear,
        String method = 'walk',
        Set<String> events = const {},
      }) => table
          .draw(
            EncounterContext(hour: hour, weather: weather, method: method, events: events),
            Random(1),
          )!
          .species;
      expect(
        [draw(0), draw(3.99), draw(4), draw(19.99), draw(20)],
        ['night', 'night', 'sun', 'sun', 'night'],
      );
      expect(draw(6, weather: Weather.rain, events: {'frost'}), 'rain');
      expect(draw(6, weather: Weather.rain, events: {'frost'}, method: 'fish'), 'winter');
      expect(() => EncounterContext(hour: 24), throwsArgumentError);
    });
    test('Integer weights use the full draw and include both level bounds', () {
      final random = Random(87);
      final reference = Random(87);
      final EncounterTable<String> pool = EncounterTable([
        EncounterSlot('rare', weight: 2, minLevel: 1, maxLevel: 3),
        EncounterSlot('common', weight: 5, minLevel: 4),
      ]);
      final levels = <int>{};
      for (var i = 0; i < 100; i++) {
        final Encounter<String> sample = pool.draw(EncounterContext(hour: 4), random)!;
        final bool rare = reference.nextInt(7) < 2;
        expect(sample.species, rare ? 'rare' : 'common');
        expect(sample.level, rare ? reference.nextInt(3) + 1 : 4);
        levels.add(sample.level);
      }
      expect(levels, containsAll([1, 2, 3, 4]));
      expect(() => EncounterSlot('bad', weight: 0, minLevel: 1), throwsArgumentError);
    });
    test('Empty pools leave the random stream untouched', () {
      final random = Random(12);
      expect(EncounterTable<int>([]).draw(EncounterContext(hour: 8), random), isNull);
      expect(random.nextInt(100), Random(12).nextInt(100));
    });
  });
  test('Ordered evolution branches use location, stats, party, items and level', () {
    final mature = Condition<Facts>((s) => s.level >= 8);
    final tall = Condition<Facts>((s) => (s.stats['height'] ?? 0) > 20);
    final pass = Condition<Facts>((s) => s.item == 'pass' || s.heldItem == 'pass');
    final near = Condition<Facts>((s) => s.location == 'oak');
    final pack = Condition<Facts>((s) => s.party.contains('bud'));
    final table = EvolutionTable<String, Facts>([
      EvolutionRule('tree', mature & near & (tall | pack)),
      EvolutionRule('shrub', pass & tall.not),
    ]);
    final Facts day = Facts(level: 10, location: 'oak', party: ['bud'], heldItem: 'pass');
    expect(table.options(day), ['tree', 'shrub']);
    expect(table.resolve(day), 'tree');
    expect(table.resolve(Facts(level: 7, stats: {'height': 25}, item: 'pass')), isNull);
    expect(table.resolve(Facts(level: 8, item: 'pass')), 'shrub');
    expect(table.resolve(Facts(level: 8, location: 'oak', stats: {'height': 21})), 'tree');
  });
  test('Party and reserve transfers respect capacity and the last usable member', () {
    const a = RosterSlot.team(0);
    const b = RosterSlot.team(1);
    const r = RosterSlot.reserve(0);
    final group = Roster<String>(
      teamSize: 2,
      reserveSize: 1,
      team: ['one'],
      validTeam: (t) => t.contains('one'),
    );
    expect(group.move(a, r), isFalse);
    expect(group.remove(a), isNull);
    expect(group.add('two')!.index, 1);
    expect(group.add('three')!.compartment, Compartment.reserve);
    expect(group.add('four'), isNull);
    expect(group.move(a, r, swap: true), isFalse);
    expect(group.move(b, r), isFalse);
    expect(group.move(b, r, swap: true), isTrue);
    expect(group.team, ['one', 'three']);
    expect(group.reserve, ['two']);
    expect(group.remove(b), 'three');
    expect(group.move(r, b), isTrue);
    expect(group[r], isNull);
    expect(group.add('two'), isNull);
    expect(() => group.team.clear(), throwsUnsupportedError);
    expect(
      () => Roster<int>(teamSize: 1, reserveSize: 1, team: [2], reserve: [2]),
      throwsArgumentError,
    );
  });

  group('Battle decisions', () {
    test('Single, multiple and preferred targets obey sides and eligibility', () {
      List<int> targets(TargetGroup group, {int? count, int? preferred}) => battleTargets(
        [0, 1, 2, 3, 4, 4],
        source: 0,
        side: (a) => a ~/ 2,
        group: group,
        eligible: (a) => a != 3,
        count: count,
        preferred: preferred,
        random: Random(5),
      );
      expect(targets(TargetGroup.self), [0]);
      expect(targets(TargetGroup.allies), [0, 1]);
      expect(targets(TargetGroup.teammates), [1]);
      expect(targets(TargetGroup.enemies), [2, 4]);
      expect(targets(TargetGroup.others), [1, 2, 4]);
      expect(targets(TargetGroup.enemies, count: 1, preferred: 4), [4]);
      expect(targets(TargetGroup.enemies, count: 2, preferred: 4), [4, 2]);
      expect(targets(TargetGroup.enemies, count: 8, preferred: 3), [2, 4]);
      expect(targets(TargetGroup.enemies, count: 1, preferred: 3).single, anyOf(2, 4));
      expect(targets(TargetGroup.everyone, count: 3).toSet().length, 3);
      expect(targets(TargetGroup.everyone, count: 0), isEmpty);
    });

    test(
      'Status refresh, channel replacement and temporary stats do not leak across simulations',
      () {
        final fx = BattleEffects<String, String>();
        expect(fx.shift('speed', -10), -6);
        expect(fx.value('speed', 80), 20);
        fx.resetStages();
        final rush = BattleEffect<String, String>('rush', turns: 2, stages: {'speed': 2});
        fx.apply(rush);
        fx.apply(BattleEffect('sleep', channel: 'body', factors: {'speed': .5}));
        expect(fx.value('speed', 80), 80);
        expect(fx.apply(BattleEffect('burn', channel: 'body')), isFalse);
        final BattleEffects<String, String> copy = fx.copy();
        expect(copy.apply(BattleEffect('burn', channel: 'body'), replace: true), isTrue);
        expect(copy.has('sleep'), isFalse);
        expect(copy.value('speed', 80), 160);
        expect(copy.tick(), isEmpty);
        expect(copy.tick(), ['rush']);
        expect(copy.value('speed', 80), 80);
        expect(fx.remaining('rush'), 2);
        fx.tick();
        fx.apply(rush);
        expect(fx.remaining('rush'), 2);
        fx.tick();
        expect(fx.tick(), ['rush']);
        expect(fx.has('sleep'), isTrue);
        expect(fx.value('speed', 80), 40);
      },
    );

    test('Rollouts isolate mutable states and share trial seeds across candidates', () {
      final engine = BattleSimulation<List<int>, int>(
        copy: (s) => [...s],
        resolve: (state, action, random) {
          state[0] += action + random.nextInt(2);
          return state;
        },
        nextAction: (state, r) => 1,
        finished: (state) => state.first > 50,
        evaluate: (state) => state.first.toDouble(),
      );
      final initial = [10];
      final List<ActionScore<int>> a = engine.rank(initial, [1, 5, 3], depth: 3, trials: 12, seed: 42);
      final List<ActionScore<int>> b = engine.rank(initial, [5, 3, 1], depth: 3, trials: 12, seed: 42);
      expect(a, b);
      expect(initial, [10]);
      expect(a.first.action, 5);
      expect(a.first.score - a.last.score, closeTo(4, 1e-10));
      expect(engine.rank([51], [1, 2]), isEmpty);
      expect(() => engine.rank(initial, [1], trials: 0), throwsArgumentError);
    });
  });

  group('Quests and economy', () {
    QuestLog<bool, int> book() => QuestLog([
      Quest<bool, int>(
        'forest',
        steps: [
          QuestStep('pick', target: 2),
          QuestStep('night', when: (night) => night),
          QuestStep('report'),
        ],
        reward: 1,
      ),
      Quest<bool, int>(
        'river',
        requires: ['forest'],
        when: (night) => !night,
        steps: [QuestStep('swim')],
        reward: 2,
      ),
    ]);
    test('Conditional steps survive loading. Full bag defers a reward exactly once', () {
      final QuestLog<bool, int> log = book();
      expect(log.start('river', false), isFalse);
      expect(log.start('forest', true), isTrue);
      expect(log.record('forest', 'report', true), isFalse);
      expect(log.record('forest', 'pick', true), isTrue);
      expect(log['forest']!.count, 1);
      log.record('forest', 'pick', true);
      const codec = SaveCodec(3);
      final QuestLog<bool, int> restored = book()..restore(codec.decode(codec.encode({'quests': log.toJson()}))['quests']);
      expect(restored['forest']!.step, 'night');
      restored.record('forest', 'night', false);
      restored.record('forest', 'report', false);
      final economy = Economy<String>(InventoryRules(capacity: (_) => 1), items: {1: 1});
      bool grant(int id) => economy.change(items: {id: 1});
      expect(restored.claim('forest', grant), isFalse);
      expect(restored.status('forest', false), QuestStatus.ready);
      expect(restored.status('river', false), QuestStatus.locked);
      expect(economy.use(1, 5, (n) => n + 1), 6);
      expect(
        restored.claim('forest', (item) {
          expect(restored.claim('forest', grant), isFalse);
          return grant(item);
        }),
        isTrue,
      );
      expect(restored.claim('forest', grant), isFalse);
      final QuestLog<bool, int> saved = book()..restore(jsonDecode(jsonEncode(restored)));
      expect(saved.status('forest', true), QuestStatus.completed);
      expect(saved.status('river', true), QuestStatus.locked);
      expect(saved.start('river', false), isTrue);
    });
    test('Skipped step, cycle detection and atomic rejection of corrupt saves', () {
      final QuestLog<bool, int> log = book()
        ..start('forest', false)
        ..record('forest', 'pick', false, amount: 2);
      expect(log['forest']!.step, 'report');
      final String before = jsonEncode(log);
      for (final Object? bad in [
        {
          'forest': {'step': 'unknown', 'claimed': false, 'count': 0},
        },
        {
          'forest': {'step': 'pick', 'claimed': false, 'count': 2},
        },
        {
          'river': {'step': null, 'claimed': true, 'count': 0},
        },
        {
          'forest': {'step': 'report', 'claimed': true, 'count': 0},
        },
      ]) {
        expect(() => log.restore(bad), throwsFormatException);
        expect(jsonEncode(log), before);
      }
      expect(
        () => QuestLog<bool, int>([
          Quest('x', requires: ['x'], steps: [QuestStep('a')], reward: 0),
        ]),
        throwsArgumentError,
      );
    });
    test('Variable multi-currency pricing, sellback, stock and refused consumption', () {
      const Currency coin = Currency.coins;
      const Currency star = Currency.stars;
      final bag = Economy<Currency>(
        InventoryRules(capacity: (_) => 3, walletLimit: 10),
        balances: {coin: 10, star: 2},
      );
      var price = 2;
      final shop = Shop<Currency>([
        ShopOffer(4, stock: 2, buy: (n) => {coin: n * price, star: n}, sell: (n) => {coin: n}),
      ]);
      final ShopQuote<Currency> old = shop.quote(4, quantity: 2)!;
      price++;
      expect(shop.trade(bag, old), isFalse);
      expect(bag.balance(coin), 10);
      expect(shop.stock(4), 2);
      expect(shop.trade(bag, shop.quote(4, quantity: 2)!), isTrue);
      expect(shop.quote(4), isNull);
      expect(bag.balance(coin), 4);
      expect(bag.balance(star), 0);
      expect(shop.trade(bag, shop.quote(4, sale: true)!), isTrue);
      expect(shop.stock(4), 1);
      expect(bag.balance(coin), 5);
      expect(shop.trade(bag, shop.quote(4)!), isFalse);
      expect(bag.balance(coin), 5);
      expect(shop.stock(4), 1);
      expect(bag.change(funds: {star: 1}, items: {4: 3}), isFalse);
      expect(bag.balance(star), 0);
      expect(bag.use<int>(4, 10, (_) => null), isNull);
      expect(bag.count(4), 1);
      expect(bag.use<int>(4, 8, (n) => n + 2), 10);
      expect(bag.count(4), 0);
      expect(bag.use<int>(4, 8, (n) => throw StateError('unreachable')), isNull);
      shop.restock(4, 4);
      expect(shop.stock(4), 5);
    });
  });
}
