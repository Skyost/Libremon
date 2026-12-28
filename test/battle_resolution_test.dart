import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/battle.dart';

void main() {
  test('A guest has private reserves and replacements validate the whole group before entry', () {
    final arena = BattleArena<List<String>, String>(
      [2, 1],
      member: (f) => f.single,
      available: (m) => m != 'injured',
    );
    arena.rosters.first.addAll(['a', 'b', 'c', 'injured']);
    final a = ['a'];
    arena.enter(0, a);
    arena.enter(1, ['b']);
    arena.enter(2, ['foe']);
    expect(arena.side(2), 1);
    expect(arena.reserves(0), ['c']);
    expect(() => arena.replacements({0: 2, 1: 2}), throwsStateError);
    expect(() => arena.replacements({0: 1}), throwsStateError);
    expect(() => arena.replacements({0: 3}), throwsStateError);
    expect(arena.occupies(0, a), isTrue);
    arena.overrides[1] = ['b', 'guest'];
    expect(arena.replacements({0: 2, 1: 1}), {0: 'c', 1: 'guest'});
    expect(arena.enter(0, ['c']), same(a));
    expect(arena.occupies(0, a), isFalse);
    expect(arena.active.keys, [0, 1, 2]);
  });

  test('Turn order can change mid-turn without a second shuffle', () {
    final random = RecordingRandom(Random(18));
    const fast = TurnRank(50);
    expect(fast.precedes(const TurnRank(1, priority: 1), random), isFalse);
    expect(fast.precedes(const TurnRank(80, bracket: 1), random), isTrue);
    expect(random.draws, isEmpty);
    fast.precedes(fast, random);
    expect(random.draws.single.op, 'bool');
    final TurnQueue<int> queue = TurnQueue([1, 2, 3, 4]);
    late List<int> shuffled;
    queue.prepare(random, (a, b) => b.compareTo(a), afterShuffle: (list) => shuffled = List.of(list));
    expect(shuffled, unorderedEquals([1, 2, 3, 4]));
    final int draws = random.draws.length;
    final seen = <int>[];
    queue.resolve((action) {
      seen.add(action);
      if (action == 4) {
        queue.reorder((a, b) => (a ~/ 2).compareTo(b ~/ 2));
      }
    });
    expect(seen, [4, 1, 3, 2]);
    expect(random.draws, hasLength(draws));
  });

  test('Typed rules use a snapshot and run on queued children before detaching', () {
    final engine = ReactionEngine<Object>();
    final rules = ReactionRules<Object, ReactionFrame<Object>>();
    final log = <Object>[];
    rules.on<String>((event, frame) => frame.react(2), when: (s) => s == 'launch');
    rules.on<int>((event, frame) => log.add((event, frame.record.cause)));
    final void Function() detach = rules.install(engine, (frame) => frame);
    rules.on<int>((event, frame) => log.add('late'));
    engine.emit('skip');
    engine.emit('launch');
    detach();
    engine.emit('launch');
    expect(log, [(2, 2)]);
  });

  test('Defeat belongs to the write scope and a no-op cannot trigger it again', () {
    final log = <Object>[];
    for (final change in [HealthChange.damage(5, 15), HealthChange.damage(0, 2), HealthChange.heal(0, 1, 5)]) {
      change.resolve(
        write: log.add,
        onDefeat: () => log.add('down'),
        scope: (apply) {
          log.add('before');
          apply();
          log.add('after');
        },
      );
    }
    expect(log, ['before', 0, 'down', 'after']);
    expect(HealthChange.heal(0, 20, 5, revive: true).delta, 5);
    expect(HealthChange.damage(5, 0, minimum: 1).delta, -1);
  });

  test('The damage breakdown records integer rounding at each step', () {
    final log = <DamageStep>[];
    final damage = DamagePipeline(11, trace: log)
      ..scale('split', 1, denominator: 2)
      ..scale('critical', 2)
      ..add('offset', 1)
      ..scale('nearest', 1, denominator: 2, rounding: DamageRounding.nearest)
      ..scale('ceiling', 1, denominator: 5, rounding: DamageRounding.up);
    expect(log.map((e) => e.after), [5, 10, 11, 6, 2]);
    expect(() => damage.scale('bad', 1, denominator: 0), throwsArgumentError);
    expect(damage.value, 2);
    expect(log, hasLength(5));
  });

  test('End-turn phases keep their snapshot and can group steps by position', () {
    final log = <String>[];
    final active = [1, 2];
    final phases = TurnPhases<String, int>(active, (phase, actor, apply) {
      log.add('$phase${actor ?? "-"}');
      apply();
    });
    phases.global('camp', active.clear);
    phases.each('heal', (_) {}, extra: [3]);
    phases.grouped([('tick', (_) {}), ('reset', (_) {})]);
    expect(log, ['camp-', 'heal1', 'heal2', 'heal3', 'tick1', 'reset1', 'tick2', 'reset2']);
  });

  test('Redirect and preferred targets precede random fallback without consuming draws', () {
    final random = RecordingRandom(Random(5));
    int? pick(int preferred, {int? redirect}) => resolveTarget(
      [0, 1, 2, 3],
      preferred: preferred,
      eligible: (i) => i != 0,
      redirects: (i) => i == redirect,
      fallback: (i) => i >= 2,
      random: random,
    );
    expect(pick(1), 1);
    expect(pick(1, redirect: 2), 2);
    expect(pick(1, redirect: 0), 1);
    expect(random.draws, isEmpty);
    expect(pick(0), isIn([2, 3]));
    expect(random.draws.single.bound, 2);
  });

  test('Each strike observes the preceding reactions, including across spread targets', () {
    bool ready = true;
    final hits = <int>[];
    final Iterable<int> strikes = strikeSequence(4, targetReady: () => true, sourceReady: () => ready, repeat: (_) => fail('no accuracy roll after defeat'));
    for (final i in strikes) {
      hits.add(i);
      ready = false;
    }
    expect(hits, [0]);
    expect(strikeSequence(3, targetReady: () => true, sourceReady: () => false, requireSourceOnFirst: false), [0]);
  });

  test('Prepare competitive orders between draws, including singleton choices', () {
    final random = RecordingRandom(Random(17));
    final log = <int>[];
    final int? result = chooseByTarget<int, int, int>(
      [0, 1, 2],
      (target) => [(target, target)],
      random,
      prepare: (action, target) {
        log.add(random.draws.length);
        return target;
      },
      accept: (target, score) => target != 1,
    );
    expect(result, 2);
    expect(log, [1, 3]);
    expect(random.draws.map((draw) => draw.bound), [1, 1, 1, 1]);
    expect(chooseReserve([1, 2, 3], (m) => (specialty: m == 3 ? null : 1, strength: m)), 1);
    expect(chooseReserve([1, 2, 3], (m) => (specialty: null, strength: m)), 3);
  });

  test('An animation counts only hits and keeps snapshots independent from the next move', () {
    final view = BattleProjection<String, ImpactTrace, String>(
      clears: (e) => e == 'reset',
      starts: (e) => e == 'start' ? ImpactTrace(3) : null,
      hit: int.tryParse,
      message: (e) => e == 'notice' ? e : null,
    );
    ['start', '1', 'recoil', 'notice', '1'].forEach(view.accept);
    final List<int> frozen = view.impact!.snapshot();
    expect(view.impact!.targets, [1]);
    expect(view.lastMessage, 'notice');
    view.accept('2');
    view.accept('reset');
    expect(frozen, [0, 2, 0]);
    expect(view.lastMessage, isNull);
    expect(view.impact, isNull);
    expect(() => view.accept('0'), throwsStateError);
  });
}
