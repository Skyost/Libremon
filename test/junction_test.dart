import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/core.dart';
import 'package:libremon/tiled.dart' show TilePreloadPlan;

import 'paths_and_stage_test.dart' show grid;

void main() {
  const Cell start = Cell(0, 0);
  const Cell end = Cell(2, 0);
  const Cell other = Cell(0, 2);
  test('Rail switches freeze at departure and the rider leaves the platform', () {
    final rail = RailNetwork<int>({
      (1, 2): [start, end],
      (1, 3): [start, other],
    });
    expect(rail.board(start, [2], (_) => 3), isNull);
    expect(rail.board(start, [1], (_) => null), isNull);
    expect(rail.board(end, [2], (_) => 1)?.$2, [end, start]);
    expect(
      RailNetwork.next(
        [
          [start, end],
          [start, other],
        ],
        start,
        Facing.down,
      ),
      other,
    );
    final ride = PlatformRide(rail.board(start, [1], (_) => 2)!.$2, Facing.right, boardFrom: const Cell(-1, 0), exitAt: const Cell(3, 0), pace: .5, step: .25);
    expect(ride.platform(.1).moving, isFalse);
    expect(ride.at(.1).moving, isTrue);
    expect(ride.at(.75).progress, .5);
    expect(ride.platform(.75).progress, .5);
    expect(ride.platform(1.4).moving, isFalse);
    expect(ride.at(1.4).moving, isTrue);
    expect(ride.at(ride.duration).to, const Cell(3, 0));
    expect(() => PlatformRide([], Facing.down), throwsArgumentError);
  });
  test('The same cell can be revisited with a newly opened door', () {
    (int, bool)? move((int, bool) s, int action) {
      final int x = s.$1 + action;
      return x < 0 || x > 2 || x == 2 && !s.$2 ? null : (x, s.$2 || x == 0);
    }

    MapSolution<(int, bool), int>? search({int? limit}) => MapAudit.solve([(1, false)], goal: (s) => s.$1 == 2, actions: (_) => [-1, 1], move: move, limit: limit);
    final MapSolution<(int, bool), int> solution = search()!;
    expect(solution.actions, [-1, 1, 1]);
    expect(solution.verify(move), isTrue);
    expect(solution.verify((s, a) => null), isFalse);
    expect(() => search(limit: 2), throwsStateError);
    expect(MapAudit.solve<int, int>([1], goal: (s) => s == 2, actions: (_) => [0], move: (s, a) => s), isNull);
  });
  test('An activity restores exactly once at a safe exit boundary', () {
    final date = DateTime(2026, 1, 1);
    final activity = ActivitySession(date, duration: const Duration(seconds: 60), units: 2);
    final team = ['a', 'b', 'c'];
    expect(() => PartyRestriction<String>.enter(team, [2], eligible: (_) => false), throwsArgumentError);
    expect(team, ['a', 'b', 'c']);
    final rest = PartyRestriction<String>.enter(team, [2, 0]);
    expect(team, ['c', 'a']);
    team[0] = 'C';
    expect(activity.reason(date.add(const Duration(minutes: 1))), SessionExit.timeout);
    expect(activity.spend(3), isFalse);
    expect(activity.spend(2), isTrue);
    expect(activity.reason(date), SessionExit.exhausted);
    expect(activity.close(SessionExit.exhausted, () => rest.restore(team)), isTrue);
    expect(activity.close(SessionExit.forced, () => fail('restored twice')), isFalse);
    expect(team, ['a', 'b', 'C']);
  });
  test('An overnight shift consumes the opening day quota and expires exclusively', () {
    final monday = DateTime(2026, 1, 5, 23);
    final night = EventSchedule(
      'night',
      quota: 2,
      windows: const [
        WeeklyWindow(days: {1}, start: 22, end: 2),
      ],
      opens: monday,
      expires: DateTime(2026, 1, 19, 23),
    );
    final flags = {'unrelated:1'};
    expect(night.claim(monday.subtract(const Duration(minutes: 1)), flags), isFalse);
    expect(night.claim(monday, flags), isTrue);
    expect(night.claim(DateTime(2026, 1, 6, 1), flags), isTrue);
    expect(night.claim(DateTime(2026, 1, 6, 1, 55), flags), isFalse);
    expect(night.left(DateTime(2026, 1, 12, 23), flags), 2);
    expect(night.claim(DateTime(2026, 1, 12, 23), flags), isTrue);
    expect(flags, {'unrelated:1', 'night:2026-01-12'});
    expect(night.left(DateTime(2026, 1, 19, 23), flags), 0);
  });
  test('Companion rules can combine all context dimensions', () {
    const CompanionContext<String> state = CompanionContext(environment: 'wet', hour: 22, mood: 2, bond: 8, health: .4, events: {'arrived'});
    final choices = <CompanionReaction<CompanionContext<String>, String>>[
      CompanionReaction('skip', when: (c) => c.health > .5),
      const CompanionReaction('skip', percent: 0),
      CompanionReaction('rest', when: (c) => c.environment == 'wet' && c.hour > 21 && c.mood > 0 && c.bond > 5 && c.events.contains('arrived')),
    ];
    expect(CompanionReaction.choose(state, choices, Random(7), fallback: 'wait'), 'rest');
  });
  test('PCM layers stay inside their section and beats realign to the loop', () {
    final List<int> times = AdaptiveScore.grid(loop: 200, frames: 600, intro: 1.5, period: 4, tempo: (n) => n < 2 ? 100 : 120);
    final score = AdaptiveScore(frames: 600, loop: 200, beats: times);
    expect(times.last, 600);
    expect(score.markers, [0, 133, 200, 314, 410, 505]);
    final pcm = ByteData(1200);
    final wave = Float32List.fromList(List.filled(200, 28000.0));
    for (int n = 0; n < 2; n++) {
      score.strike(pcm, 100, wave, 1, guard: 0, attack: 1, release: 1);
    }
    expect(pcm.getInt16(300, Endian.little), 32767);
    expect(pcm.getInt16(400, Endian.little), 0);
    expect(AdaptiveScore.intensity(25, 100, thresholds: [.5, .25]), 2);
  });
  test('Independent tab selections survive filters and sorting, grid wraps by page', () {
    final tabs = TabMenu<int, int>([0, 1], 0)..refresh([1, 2, 3, 4, 5, 6, 7], group: (e) => e % 2, filters: [(e) => e > 1, (e) => e < 7]);
    expect(tabs.items, [2, 4, 6]);
    tabs
      ..move(Facing.down)
      ..move(Facing.right);
    expect(tabs.selected, 3);
    tabs
      ..move(Facing.down)
      ..reorder((a, b) => b.compareTo(a))
      ..move(Facing.left);
    expect(tabs.selected, 4);
    tabs.move(Facing.right);
    expect(tabs.selected, 5);
    const cells = MenuGrid(3, 2, 2);
    expect(cells.move(5, Facing.right), 9);
    expect(cells.move(9, Facing.left), 5);
    expect(cells.move(0, Facing.up), 3);
  });
  test('A delayed reply is revalidated and stale callbacks cannot grant twice', () {
    bool open = true;
    int count = 0;
    final Conversation chat = DialogueScript.branch(
      {
        'start': DialogueNode(
          'A',
          'Hi {{who}}',
          replies: [
            DialogueReply(
              'Take',
              to: 'end',
              when: (_) => open,
              apply: (v) {
                v['gift'] = 'fruit';
                count++;
              },
            ),
            const DialogueReply('Wait', to: 'start'),
          ],
        ),
        'end': const DialogueNode('B', '{{gift}}'),
      },
      'start',
      variables: {'who': 'Alex'},
    );
    late ConversationPage page;
    chat.play((p) => page = p);
    expect(page.text, 'Hi Alex');
    final void Function(int) old = page.choose;
    open = false;
    old(0);
    expect(page.options, ['Wait']);
    open = true;
    page.choose(0);
    page.choose(0);
    old(0);
    expect(page.text, 'fruit');
    expect(count, 1);
    page.choose(0);
    expect(chat.current, isNull);
  });
  test('Large ticks hit all four marker tracks at the correct actor pose', () {
    final stage = StoryStage<String>(grid(['...']))..enter('a', start, Facing.right);
    final seen = <(StageChannel, double)>[];
    stage.play([
      stage.perform(
        {
          'a': StageWalk([start, end], Facing.right, pace: 1),
        },
        markers: [
          for (final StageChannel channel in StageChannel.values) StageMarker(.5, channel, () => seen.add((channel, stage.pose('a').progress))),
        ],
      ),
    ]);
    stage.tick(4);
    expect(seen, [for (final StageChannel c in StageChannel.values) (c, .5)]);
    expect(stage.playing, isFalse);
    stage.play([
      stage.perform(
        {},
        markers: [
          StageMarker(.2, StageChannel.sound, stage.cancel),
          StageMarker(.2, StageChannel.light, () => fail('late callback')),
        ],
      ),
    ]);
    stage.tick(1);
    expect(stage.playing, isFalse);
  });
  test('One active IO, cancellation before and during load, latest visible first', () async {
    final gate = Completer<void>();
    final loading = <int>[];
    final released = <int>[];
    int frames = 0;
    int updates = 0;
    final pool = ResourcePool<int>(
      capacity: 4,
      maxBytes: 8,
      bytesOf: (_) => 4,
      batchSize: 1,
      nextFrame: () async {
        frames++;
      },
      load: (keys) async {
        loading.add(keys.single);
        await gate.future;
      },
      release: released.add,
      onReady: () => updates++,
    );
    final Future<void> one = pool.sync([1], ahead: [2, 3, 4], priority: (k) => k);
    await Future<void>.delayed(Duration.zero);
    pool.cancelWhere((k) => k == 1 || k == 2);
    final Future<void> two = pool.sync([5], ahead: [3, 4], priority: (k) => k);
    gate.complete();
    await Future.wait([one, two]);
    expect(loading, [1, 5, 4, 3]);
    expect(frames, 3);
    expect(updates, 3);
    expect(released, [1]);
    expect(pool.residentBytes, 12);
    pool.trim();
    expect(released, [1, 4]);
    expect(pool.ready(5), isTrue);
    expect(pool.residentBytes, 8);
    await pool.sync([3, 5], ahead: [4]);
    expect(loading, [1, 5, 4, 3]);
    pool.dispose();
    expect(pool.residentBytes, 0);
  });
  test('Seam direction, duplicate neighbours, pinned costs and layer order', () {
    final TilePreloadPlan<String> plan = TilePreloadPlan(
      'home',
      [
        ('near', const Rect.fromLTWH(90, 0, 20, 20)),
        ('west', const Rect.fromLTWH(-30, 0, 20, 100)),
        ('east', const Rect.fromLTWH(120, 0, 20, 100)),
        ('east', const Rect.fromLTWH(160, 0, 20, 100)),
      ],
      view: const Rect.fromLTWH(0, 0, 100, 100),
      margin: 70,
      heading: const Offset(60, 0),
    );
    expect(plan.visible, {'home', 'near'});
    expect(plan.neighboursInOrder.map((e) => e.$1), ['east', 'west']);
    expect(plan.reserve(30, (_) => 10).single.$1, 'east');
    expect(plan.reserve(20, (_) => 10), isEmpty);
    expect(TilePreloadPlan.missing([1, 2, 3], (k) => k == 2), [1, 3]);
  });
  test('End-turn phases, repeating triggers and independent slot effects', () {
    final spot = BattleEffects<String, int>();
    spot.delayed
      ..schedule('heal', 2)
      ..schedule('pulse', 1, interval: 2);
    spot.apply(BattleEffect('barrier', turns: 1));
    final ({List<String> due, List<String> expired}) turn = spot.endTurn();
    expect(turn.due, ['pulse']);
    expect(turn.expired, ['barrier']);
    final BattleEffects<String, int> branch = spot.copy();
    expect(branch.endTurn().due, ['heal']);
    expect(branch.endTurn().due, ['pulse']);
    expect(spot.delayed['heal'], 1);
    spot.delayed['heal'] = 0;
    expect(spot.endTurn().due, isEmpty);
  });
  test('Checkpoint trials isolate sources and restore the same seed stream', () async {
    final search = BattleSimulation<List<int>, int>(
      copy: List.of,
      resolve: (s, a, rng) => s..add(a + rng.nextInt(9)),
      evaluate: (s) => s.reduce((a, b) => a + b).toDouble(),
      nextAction: (_, rng) => 1,
    );
    final initial = [2];
    final SimulationCheckpoint<List<int>> point = search.checkpoint(initial);
    final List<ActionScore<int>> expected = search.rank(initial, [2, 4], depth: 3, trials: 4);
    initial.add(5);
    (await point.restore()).add(9);
    expect(await search.rankFrom(point, [2, 4], depth: 3, trials: 4), expected);
    expect(await point.restore(), [2]);
  });
}
