import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/core.dart';

import 'paths_and_stage_test.dart' show grid;

void main() {
  const Cell start = Cell(0, 0);
  const Cell east = Cell(1, 0);
  const Cell far = Cell(2, 0);
  const Cell south = Cell(0, 1);
  test('Context precedence, access checks and committed landing', () {
    expect(
      interactAt<String, String>(terrain: () => false, actor: () => 'actor', faceAndRead: (s) => s, sign: () => fail('sign'), story: (key) => key == 'actor', examine: (_) => fail('fallback')),
      isTrue,
    );
    expect(traversal(from: start, exit: far, user: 2, unlocked: false, clear: (_, _) => fail('locked')), isNull);
    expect(traversal(from: start, exit: far, user: 2, unlocked: true, clear: (_, _) => true), (user: 2, exit: far));
    final calls = <Object>[];
    void warp(int key, Cell cell, Facing face, {required bool autosave}) => calls.add((key, cell, face, autosave));
    transferTo(7, (far, Facing.left), warp: warp, immediate: () => calls.add('override'), onEnter: () => fail('deferred'));
    transferTo(8, (east, Facing.down), warp: warp, onEnter: () => false, after: () => calls.add('arrival'));
    transferTo(9, (start, Facing.right), warp: warp, onEnter: () => true);
    expect(calls, [(7, far, Facing.left, false), 'override', (8, east, Facing.down, false), 'arrival', (9, start, Facing.right, true)]);
    for (final PassageKind kind in PassageKind.values) {
      final time = PassageTimeline(kind);
      expect(time.fade, 0);
      time.age = 1;
      expect(time.finished, isTrue);
    }
  });
  test('Atlas travel filters and persistent markers', () {
    final atlas = RegionalAtlas<int>(
      [0, 1, 2, 3],
      center: (id) => Point(id.toDouble(), 0),
      bounds: (id) => Rectangle<num>(id, 0, 1, 1),
      visible: (id) => id != 1,
      canTravel: (id) => id.isEven,
      travelOnly: true,
    );
    expect(atlas.spots, [0, 2]);
    expect(atlas.move(0, Facing.right), 2);
    expect(atlas.cycle(0, -1), 2);
    expect(atlas.pointAt(const Point(2.1, 0)), 2);
    expect(atlas.locate((id) => id == 3, fallback: 0), 0);
    final flags = {'story'};
    final markers = MapMarkers(flags, count: 3)..[7] = 1;
    expect(MapMarkers(flags, count: 3)[7], 1);
    expect(() => markers[7] = 3, throwsRangeError);
    markers[7] = null;
    expect(flags, {'story'});
  });
  test('Concurrent loading, hot set larger than capacity, trim and closure', () async {
    final batches = <List<int>>[];
    final released = <int>[];
    final gate = Completer<void>();
    final cache = ResourcePool<int>(
      capacity: 2,
      load: (ids) async {
        batches.add(ids);
        await gate.future;
      },
      release: released.add,
    );
    final Future<void> one = cache.sync([1], ahead: [2, 4]);
    final Future<void> two = cache.sync([1, 2, 3]);
    gate.complete();
    await Future.wait([one, two]);
    expect(batches, [
      [1, 2],
      [3],
    ]);
    cache.trim();
    expect(released, isEmpty);
    await cache.sync([2, 3]);
    expect(cache.needsTrim, isTrue);
    cache.trim();
    expect(released, [1]);
    expect(cache.ready(1), isFalse);
    cache.dispose();
    expect(released, [1, 2, 3]);
    expect(() => cache.sync([]), throwsStateError);
  });
  test('Retry partial failure and reclaim a late asynchronous completion', () async {
    final gate = Completer<void>();
    final releases = <int>[];
    int loads = 0;
    int updates = 0;
    final cache = ResourcePool<int>(
      capacity: 1,
      release: releases.add,
      onReady: () => updates++,
      load: (ids) async {
        if (++loads == 1) {
          throw StateError('failed');
        }
        await gate.future;
      },
    );
    await expectLater(cache.sync([4]), throwsStateError);
    final Future<void> retry = cache.sync([4]);
    await Future<void>.delayed(Duration.zero);
    cache.dispose();
    gate.complete();
    await retry;
    expect(releases, [4, 4]);
    expect(updates, 0);
  });
  test('Restoration, eligibility and shared training limits', () {
    final use = ItemUse<Map<String, int>>([
      for (final String k in ['a', 'b']) (spent) => restoreSpent(spent, k, 3),
    ], allowed: (target) => target.containsKey('a'));
    final spent = {'a': 5, 'b': 2};
    expect(use.apply({'b': 3}), isFalse);
    expect(use.apply(spent), isTrue);
    expect(spent, {'a': 2, 'b': 0});
    final stats = [4, 5];
    expect(adjustTraining(stats, 0, 4, limit: 8, budget: 10), isTrue);
    expect(stats, [5, 5]);
    expect(adjustTraining(stats, 0, 1, limit: 8, budget: 10), isFalse);
  });
  test('Restricted theft, deferred consumption and restoration', () {
    final items = [0, 5];
    EquipmentSlot<int> slot(int i) => EquipmentSlot(read: () => items[i], write: (v) => items[i] = v, empty: 0);
    final EquipmentSlot<int> a = slot(0);
    final EquipmentSlot<int> b = slot(1);
    expect(a.exchange(b, steal: true, allowed: (_, _) => false), isFalse);
    expect(a.exchange(b, steal: true), isTrue);
    expect(b.canTrigger(5, active: true), isFalse);
    expect(a.canTrigger(5, active: false), isFalse);
    final used = <int>[];
    a.consume(5, used.add);
    expect(() => a.consume(5, used.add), throwsStateError);
    expect(a.restore(used.single), isTrue);
    expect(a.restore(5), isFalse);
  });
  test('Conveyors stop on cycles, pushes sweep every edge and switches reset locally', () {
    final List<Cell> path = conveyorPath(start, heading: (p, _) => p == start ? Facing.right : Facing.left, canEnter: (_, _) => true);
    expect(path, [start, east, start]);
    const box = CellBox(start, 2, 2);
    expect(moveBlock(box, Facing.right, steps: 3, free: (p) => p != const Cell(2, 1)), isNull);
    expect(moveBlock(box, Facing.right, steps: 3, free: (_) => true)?.origin, const Cell(3, 0));
    final flags = {'quest'};
    final SwitchBoard<String> board = SwitchBoard(
      flags,
      {
        'a': [1, 2],
        'b': [2],
      },
      closedInitially: {2},
      overrideOpen: 'open',
    )..toggle('a');
    expect(board.closed(2), isFalse);
    board.toggle('b');
    expect(board.closed(2), isTrue);
    flags.add('open');
    expect(board.closed(2), isFalse);
    board.reset();
    expect(flags, {'quest'});
    expect(board.closed(2), isTrue);
  });
  test('Footprints, habitat age and earliest encounter bonuses', () {
    final layout = HabitatLayout<int>({}, limit: 2, size: (_) => (2, 1));
    expect(layout.place(start, 0, (_) => true), isTrue);
    expect(layout.place(east, 0, (_) => true), isFalse);
    expect(layout.place(south, 0, (p) => p.x == 0), isFalse);
    expect(layout.place(south, 0, (_) => true), isTrue);
    expect(layout.place(far, 0, (_) => true), isFalse);
    int score(int age, int type) => 1 + age ~/ 10;
    expect(layout.influence(age: 13, categories: 1, category: (i) => i, value: score), [4]);
    expect(layout.plan([5], age: 3, last: 30, step: 10, value: score)?.days, 17);
  });
  test('Nearest eligible point, bearing and signal strength', () {
    final Cell? d = ProximitySignal.nearestOffset(start, {east: false, far: true, const Cell(-3, 0): true}, radius: 2, available: (v) => v);
    final signal = ProximitySignal(d!);
    expect(signal.distance, 2);
    expect(signal.direction, Facing.right);
    expect(signal.strength, 3);
    expect(ProximitySignal.tone(3).gain, greaterThan(ProximitySignal.tone(1).gain));
    expect(const ProximitySignal(start).direction, isNull);
  });
  test('Reflex window is half-open and empty casts consume no random draw', () {
    final rng = Random(7);
    expect(ReflexWindow.schedule(rng, present: false, delay: 1, slots: 2), isNull);
    final double? cue = ReflexWindow.schedule(rng, present: true, delay: 1, slots: 2);
    expect(cue, 1 + Random(7).nextInt(2));
    final reaction = ReflexWindow(cue, .25);
    expect(reaction.at(0), ReflexResult.early);
    expect(reaction.at(cue!), ReflexResult.success);
    expect(reaction.at(reaction.deadline), ReflexResult.late);
    expect(ReflexWindow(null, 1).at(5), ReflexResult.absent);
  });
  test('Progression, personal bests and distinct unlocks', () {
    final earned = <String>{};
    final medals = <int, int>{};
    final scores = [0, 2];
    final award = Distinction<String, List<int>>('medal', (list) => Records.achieved(list, [3, 2]));
    expect(award.grant(earned, scores), isFalse);
    Records.add(scores, 0, 5, limit: 3);
    expect(award.grant(earned, scores), isTrue);
    expect(award.grant(earned, scores), isFalse);
    expect(Records.improve(scores, 1, 7), isTrue);
    expect(Records.improve(scores, 1, 6), isFalse);
    expect(Records.medal(medals, 4, 2), isTrue);
    expect(Records.medal(medals, 4, 2), isFalse);
    expect(Records.trophies(2, 7, [7, 4, 2, 4]), [4, 7]);
  });
  test('A walker reserves both cells until the end of the animation', () {
    final Wanderer<String> w = Wanderer('guard', start, behavior: WanderBehavior.sentry, facing: Facing.right);
    final group = Wanderers<String>()..add(w);
    w.wait = 0;
    final trace = <String>[];
    group.tick(.1, canEnter: (_, _, _) => true, onMove: (a) => trace.add(a.id));
    expect(group.at(start), same(w));
    expect(group.at(east), same(w));
    group.tick(
      .4,
      canEnter: (_, _, _) => true,
      onStop: (a) {
        trace.add('stop');
        return true;
      },
    );
    expect(group.at(start), isNull);
    expect(trace, ['guard', 'stop']);
  });
  test('Shorter tracks wait at each barrier and the final poses persist', () {
    final stage = StoryStage<String>(grid(['...', '...']))
      ..enter('a', start, Facing.right)
      ..enter('b', south, Facing.right);
    final score = Choreography<String, String>(
      stage.positions,
      [
        {
          'a': [('step', Facing.right, 2)],
          'b': [('step', Facing.right, 1)],
        },
        {
          'b': [('step', Facing.right, 1)],
        },
      ],
      seconds: (_) => 1,
      distance: (_) => 1,
      gap: .5,
    );
    expect(score.phaseStarts, [0, 2.5]);
    stage.play([stage.choreograph(score)]);
    stage.tick(2.25);
    expect(stage.pose('b').to, const Cell(1, 1));
    expect(stage.pose('a').to, far);
    stage.tick(2);
    expect(stage.playing, isFalse);
    expect(stage.pose('b').to, const Cell(2, 1));
  });
  test('Skipped reactions allocate neither IDs nor journal rows', () {
    final engine = ReactionEngine<String>();
    final journal = BattleJournal({});
    final Random rng = journal.causalRandom(source: Random(5), cause: () => engine.current?.id);
    int charges = 1;
    journal.attach(engine, encode: (e) => {'type': e}, snapshot: () => {'charges': charges});
    engine.run<void>('start', (frame) {
      for (int i = 0; i < 2; i++) {
        frame.reactWhen('spend', (_) {
          charges--;
          rng.nextInt(8);
        }, when: () => charges > 0);
      }
    });
    expect(engine.lastId, 2);
    expect(journal.rows.singleWhere((r) => r['kind'] == 'draw')['cause'], 2);
    expect(journal.rows.singleWhere((r) => r['kind'] == 'change')['cause'], 2);
  });
  test('Replay verification requires progress and a complete prefix to branch', () {
    final journal = BattleJournal({})..command({'move': 1});
    expect(() => BattleJournal.replay(journal.toJson(), setup: (_) {}, execute: (_) {}, executeRecordsCommand: true), throwsA(isA<JournalDivergence>()));
    final BattleJournal branch = BattleJournal.replay(journal.toJson(), setup: (_) {}, execute: (_) {})
      ..resumeRecording()
      ..command({'move': 2});
    expect(branch.rows, hasLength(2));
    expect(journal.rows, hasLength(1));
  });
  test('Debug registry rejects duplicate names, unknown commands and unavailable actions', () {
    bool locked = false;
    final show = DebugCommand.syntax('show name', 1, 2, (args) => args.join(' '));
    final actions = DebugCommands([show], blocked: (_) => locked ? 'busy' : null);
    expect(actions.execute('SHOW  map  1'), 'map 1');
    expect(actions.execute('?'), 'show name');
    expect(() => DebugCommands([show, show]), throwsArgumentError);
    expect(() => actions.execute('x'), throwsFormatException);
    expect(() => actions.execute('show'), throwsFormatException);
    locked = true;
    expect(() => actions.execute('show'), throwsFormatException);
  });
}
