import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

class _Rolls implements Random {
  _Rolls(this.values);
  final List<int> values;
  int draws = 0;
  @override
  int nextInt(int max) {
    expect(max, 100);
    return values[draws++];
  }

  @override
  bool nextBool() => throw UnsupportedError('bool');
  @override
  double nextDouble() => throw UnsupportedError('double');
}

void main() {
  test('Calendar, play time and world time advance independently', () {
    var date = DateTime(2024, 2, 28, 23, 59);
    final clock = GameClock(now: () => date);
    final int first = clock.dayNumber;
    final world = WorldTime()..hour = 23.5;
    bool tick() => world.advanceWorld(30, active: true, setHour: (h) => world.hour = h);
    expect(tick(), isTrue);
    expect(world.hour, 0);
    expect(clock.dayKey, '2024-02-28');
    clock.advance(3, active: false);
    clock.advance(1.25, active: true);
    world.cycle = false;
    expect(tick(), isFalse);
    date = DateTime(2024, 2, 29);
    expect(clock.dayNumber, first + 1);
    expect(clock.played, 1.25);
    world.hour = 19;
    expect(world.daylight && world.night, isTrue);
  });

  test('A daily marker only replaces its own date', () {
    final flags = {'gift:2025-01-03', 'giftHeld:7', 'gift'};
    final day = DailyMarker('gift', '2025-01-04');
    expect(day.claimed(flags), isFalse);
    day.mark(flags);
    day.mark(flags);
    expect(flags, {'gift:2025-01-04', 'giftHeld:7', 'gift'});
  });

  test('Events keep a stable priority, report blockers and bound their history', () {
    const (Trigger, String) route = (Trigger.step, 'A');
    final hits = <String>[];
    final rules = <EventRule<int>>[
      EventRule('a', route, (_) => hits.add('a')),
      EventRule('b', route, (_) => hits.add('b')),
      EventRule(
        'c',
        route,
        (_) => hits.add('c'),
        priority: 1,
        when: {'level': (n) => n > 1, 'even': (n) => n.isEven},
      ),
    ];
    final EventRouter<int> router = EventRouter(rules, historyLimit: 1);
    expect(router.inspect(route, 1).first.blockedBy, ['level', 'even']);
    expect(hits, isEmpty);
    expect(router.dispatch((Trigger.enter, 'A'), 2), isFalse);
    router.dispatch(route, 1);
    router.dispatch(route, 2);
    expect(hits, ['a', 'c']);
    expect(router.history.single.id, 'c');
    expect(() => EventRouter([...rules, rules.first]), throwsArgumentError);
  });

  test('A sequence ignores duplicate, stale and late continuations', () {
    var count = 0;
    final callbacks = <Continue>[];
    final scene = Sequence();
    scene.play([
      Sequence.parallel([callbacks.add, callbacks.add]),
      callbacks.add,
    ], then: () => count++);
    callbacks.first();
    callbacks.first();
    expect(callbacks, hasLength(2));
    callbacks[1]();
    expect(callbacks, hasLength(3));
    scene.cancel();
    callbacks.last();
    expect(count, 0);
    scene.play(List<Beat>.filled(20000, (next) => next()), then: () => count++);
    expect(count, 1);
  });

  test('Dialogue keeps rewards, questions and the default dismissal', () {
    final script = DialogueScript<int>([('A', '1'), ('B', '2')], rewards: {1: 7});
    final seen = <DialoguePage<int>>[];
    final callbacks = <Continue?>[];
    script.play((page, next) {
      seen.add(page);
      callbacks.add(next);
    });
    expect(seen.single.speaker, 'A');
    callbacks.first!();
    callbacks.first!();
    expect(seen, hasLength(2));
    expect(seen.last.reward, 7);
    expect(callbacks.last, isNull);
    expect(splitQuestion('One\nTwo\n?\n').introduction, ['One', 'Two']);
    expect(splitQuestion('?').question, '?');
    var ended = 0;
    script.play((page, next) => next!(), then: () => ended++);
    expect(ended, 1);
  });

  test('Grace steps and failed pace checks save random draws', () {
    final rng = _Rolls([90, 90, 45, 99, 50, 10]);
    final steps = EncounterSteps<int>(reversalBonus: (n) => n >= 2 ? 50 : 0);
    bool roll(int facing, {int rate = 100, bool eligible = true}) => steps.roll(
      random: rng,
      eligible: eligible,
      rate: () => rate,
      direction: facing,
      opposite: -facing,
      pace: 20,
    );
    expect(roll(1, eligible: false), isFalse);
    expect(roll(1) || roll(1) || roll(1, rate: 0), isFalse);
    expect(rng.draws, 0);
    expect(roll(1) || roll(-1), isFalse);
    expect(rng.draws, 2);
    expect(roll(1), isTrue);
    expect(rng.draws, 4);
    expect(roll(-1), isTrue, reason: 'two reversals add 50 to the pace');
  });

  test('Transactions check every stack and the wallet limit', () {
    final rules = InventoryRules(capacity: (id) => id == 1 ? 1 : 999, walletLimit: 100);
    int count(int id) => id == 1 ? 1 : 20;
    expect(rules.plan(money: 50, count: count, changes: {2: -10, 1: 1}), isNull);
    expect(rules.plan(money: 99, count: count, cash: 2, changes: {2: -1}), isNull);
    expect(rules.tradeLimit(item: 2, count: 20, money: 95, price: 2, sale: true), 2);
    final Receipt result = rules.plan(money: 50, count: count, cash: -50, changes: {1: -1, 2: 2})!;
    expect(result.stacks, {1: 0, 2: 22});
    expect(result.money, 0);
  });

  test('Growth follows any curve and stops at the level cap', () {
    int curve(int level) => level * level;
    expect(growth(level: 2, xp: 1, gained: 12, threshold: curve), (level: 4, xp: 1));
    expect(growth(level: 99, xp: 5, gained: 500, threshold: curve), (level: 100, xp: 0));
    expect(growth(level: 9, xp: 0, gained: 500, threshold: curve, maxLevel: 10), (
      level: 10,
      xp: 0,
    ));
  });

  test('Ties have their own rule in each ranking', () {
    expect(sharedRank(4, [5, 4, 3]), 2);
    expect(podiumOrder(['a', 'b', 'c'], (_) => 1), ['c', 'a', 'b']);
    const rewards = SeriesRewards(7, [0, 2, 4], milestones: {21: 20});
    expect(
      [
        for (final n in [0, 6, 7, 21, 35]) rewards.payout(n),
      ],
      [0, 0, 2, 20, 4],
    );
  });

  test('Grid levels, ramps and coordinates', () {
    expect(FieldGrid.flat.allows(const Point(0, 0), const Point(1, 0)), isTrue);
    final grid = FieldGrid.parse(
      {
        'levels': [
          [1, 0, 1],
          [2, 0, 1],
        ],
        'links': [
          [0, 0, 1, 0],
        ],
      },
      4,
      4,
    );
    expect(grid.allows(const Point(0, 0), const Point(1, 0)), isTrue);
    expect(grid.allows(const Point(1, 0), const Point(0, 0)), isFalse);
    expect(grid.allows(const Point(1, 0), const Point(2, 0)), isTrue);
    expect(grid.allows(const Point(2, 0), const Point(3, 0)), isFalse);
    expect(
      () => FieldGrid.parse(
        {
          'levels': [
            [9, 9, 1],
          ],
        },
        4,
        4,
      ),
      throwsFormatException,
    );
    expect(() => FieldGrid.parse({'height': []}, 4, 4), throwsFormatException);
    expect(fieldCell(70, 31), const Point(2, 0));
    expect(groundPoint(const Point(1, 1), tileSize: 16), const Point(24.0, 29.0));
    expect(Facing.left.opposite, Facing.right);
    expect(Facing.up.delta, const Point(0, -1));
  });

  test('Layers sort by level, depth, then subject', () {
    final order = <String>[];
    FieldLayers()
      ..add(10, () => order.add('player'), tie: FieldOrder.player)
      ..add(10, () => order.add('tree'))
      ..add(5, () => order.add('bridge'), level: 1)
      ..add(2, () => order.add('rock'))
      ..draw();
    expect(order, ['rock', 'tree', 'player', 'bridge']);
  });

  test('Lights near the focus win the shader slots', () {
    const size = Size(100, 100);
    const near = Light(Offset(50, 50), 10, 1);
    const far = Light(Offset.zero, 10, 1);
    const hidden = Light(Offset(500, 500), 10, 1);
    expect(visibleLights([far, hidden, near], size, const Offset(50, 50), slots: 1), [near]);
    expect(visibleLights([far, near], size, Offset.zero), [far, near]);
    expect(const Light(Offset.zero, 1, 2, pulse: Pulse.steady).intensity(3), 2);
  });

  test('Ambience settings survive a round trip', () {
    final a = Ambience()
      ..hour = 12
      ..weather = Weather.rain
      ..speed = TextSpeed.fast
      ..contrast = 1.2;
    a.effects.remove(VisualEffect.bloom);
    final b = Ambience()..restore(a.toJson());
    expect(b.toJson(), a.toJson());
    expect(b.has(VisualEffect.bloom), isFalse);
    expect(b.day, 1);
  });
}
