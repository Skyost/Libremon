import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

const Map<String, Surface> legend = {'.': Surface.floor, '#': Surface.wall, '~': Surface.water};

enum Layer { ui, field }

sealed class Ping {}

class Hit extends Ping {
  Hit(this.damage);
  final int damage;
}

void main() {
  group('Wanderers', () {
    test('stay within range and never enter blocked cells', () {
      final crowd = Wanderers<String>(seed: 4);
      crowd.add(Wanderer('a', const Cell(5, 5), behavior: WanderBehavior.roam));
      final Wanderer<String> w = crowd['a']!;
      for (var i = 0; i < 400; i++) {
        crowd.tick(.1, canEnter: (_, _, to) => to != const Cell(6, 5));
        expect((w.cell.x - 5).abs() <= 1 && (w.cell.y - 5).abs() <= 1, isTrue);
        expect(w.cell, isNot(const Cell(6, 5)));
      }
    });

    test('vertical walkers never move sideways, spinners turn clockwise', () {
      final crowd = Wanderers<int>(seed: 1);
      crowd.add(Wanderer(0, const Cell(2, 2), behavior: WanderBehavior.vertical, rangeY: 3));
      crowd.add(Wanderer(1, const Cell(8, 8), behavior: WanderBehavior.spinClockwise));
      final seen = <Facing>[];
      for (var i = 0; i < 300; i++) {
        for (final Wanderer<int> w in crowd.tick(.1, canEnter: (_, _, _) => true)) {
          if (w.id == 1) {
            seen.add(w.facing);
          }
        }
        expect(crowd[0]!.cell.x, 2);
      }
      expect(seen.take(4), [Facing.left, Facing.up, Facing.right, Facing.down]);
    });

    test('do not start steps while not idle', () {
      final crowd = Wanderers<int>();
      crowd.add(Wanderer(0, const Cell(0, 0), behavior: WanderBehavior.roam));
      for (var i = 0; i < 100; i++) {
        crowd.tick(.1, canEnter: (_, _, _) => true, idle: false);
      }
      expect(crowd[0]!.cell, const Cell(0, 0));
    });
  });

  test('Line of sight stops at walls and reports the distance', () {
    bool open(Cell _, Cell to) => to.x != 4;
    int? look(Cell target) => sightDistance(
      from: const Cell(0, 0),
      facing: Facing.right,
      range: 5,
      target: target,
      canEnter: open,
    );
    expect(look(const Cell(3, 0)), 3);
    expect(look(const Cell(5, 0)), isNull);
    expect(look(const Cell(1, 1)), isNull);
    expect(approachPath(const Cell(0, 0), Facing.right, 3), [const Cell(1, 0), const Cell(2, 0)]);
  });

  test('A follower takes the leader’s previous cell and passes on a side', () {
    final trail = FollowerTrail(const Cell(0, 0));
    trail.step(const Cell(1, 0), facing: Facing.right);
    trail.progress = 1;
    trail.step(const Cell(2, 0), facing: Facing.right);
    trail.progress = 1;
    expect((trail.previous, trail.leader), (const Cell(1, 0), const Cell(2, 0)));
    expect(trail.followerFacing, Facing.right);
    trail.step(const Cell(1, 0), facing: Facing.left, free: (_) => true);
    trail.progress = .5;
    Offset foot(Cell p) => Offset(p.x * 32.0, p.y * 32.0);
    expect(trail.followerAt(foot).dy, isNot(0));
    expect(trail.leaderAt(foot), const Offset(48, 0));
  });

  group('Battle journal', () {
    Map<String, Object?> runBattle(BattleJournal journal, List<Map<String, Object?>> commands) {
      final engine = ReactionEngine<Ping>();
      var hp = 20;
      final Random random = journal.random(Random(3));
      engine.listen((event, _) {
        if (event case Hit(:final damage)) {
          hp -= damage + random.nextInt(3);
        }
      });
      journal.attach(
        engine,
        encode: (e) => {'type': 'hit', 'damage': (e as Hit).damage},
        snapshot: () => {'hp': hp},
      );
      void execute(Map<String, Object?> c) => engine.emit(Hit(c['damage'] as int));
      if (!journal.replaying) {
        for (final c in commands) {
          journal.command(c);
          execute(c);
        }
      }
      return {'hp': hp, 'execute': execute};
    }

    test('records commands, events, draws and changes, then replays them', () {
      final journal = BattleJournal({'hp': 20});
      runBattle(journal, [
        {'damage': 4},
        {'damage': 2},
      ]);
      journal.checkpoint(1, {'done': true});
      final List<Object?> kinds = journal.rows.map((r) => r['kind']).toList();
      expect(kinds, containsAllInOrder(['command', 'event', 'draw', 'change', 'command']));
      final Map<String, Object?> json = journal.toJson();
      late void Function(Map<String, Object?>) execute;
      final BattleJournal replay = BattleJournal.replay(
        {
          ...json,
          'rows': [...(json['rows'] as List)]..removeLast(),
        },
        setup: (j) => execute = runBattle(j, const [])['execute'] as void Function(Map<String, Object?>),
        execute: (c) => execute(c),
      );
      expect(replay.rows.length, (json['rows'] as List).length - 1);
    });

    test('reports the first diverging row', () {
      final journal = BattleJournal({'hp': 20});
      runBattle(journal, [
        {'damage': 4},
      ]);
      final Map<String, Object?> json = journal.toJson();
      final rows = [...(json['rows'] as List)];
      final int i = rows.indexWhere((r) => r['kind'] == 'change');
      rows[i] = {...rows[i] as Map, 'after': 999};
      late void Function(Map<String, Object?>) execute;
      expect(
        () => BattleJournal.replay(
          {...json, 'rows': rows},
          setup: (j) => execute = runBattle(j, const [])['execute'] as void Function(Map<String, Object?>),
          execute: (c) => execute(c),
        ),
        throwsA(isA<JournalDivergence>().having((d) => d.path, 'path', 'row.after')),
      );
    });
  });

  group('Audio', () {
    test('Sound banks round-trip and reject bad data', () {
      final Uint8List bytes = SoundBank.pack({
        7: Uint8List.fromList([1, 0, 2, 0]),
        9: Uint8List.fromList([3, 0]),
      });
      final bank = SoundBank(ByteData.sublistView(bytes));
      expect(bank.pcm(7), [1, 0, 2, 0]);
      expect(bank.keys.toSet(), {7, 9});
      expect(() => SoundBank(ByteData(4)), throwsFormatException);
      final Uint8List louder = resamplePcm16(bank.pcm(7), gain: 2);
      expect(ByteData.sublistView(louder).getInt16(2, Endian.little), 4);
      expect(resamplePcm16(Uint8List(8), speed: 2).length, 4);
    });

    test('Music follows the selection, focus and the setting', () async {
      final log = <String>[];
      String? wanted = 'town';
      final music = MusicDirector<String>(_FakeOutput(log), select: () => wanted);
      music.sync();
      await music.settled;
      expect(log, ['load town', 'resume']);
      music.active = false;
      await music.settled;
      expect(log.last, 'pause');
      music.active = true;
      await music.settled;
      expect(log.last, 'resume');
      wanted = 'battle';
      music.sync();
      await music.settled;
      expect(log.sublist(log.length - 2), ['load battle', 'resume']);
      await music.dispose();
    });

    test('Sound channels drop superseded sounds', () async {
      final played = <int>[];
      final bank = SoundBank(
        ByteData.sublistView(SoundBank.pack({1: Uint8List(2), 2: Uint8List(4)})),
      );
      final sounds = SoundChannels<Layer>(
        Layer.values,
        load: () async => bank,
        emit: (_, pcm) async => played.add(pcm.length),
        stop: () async {},
      );
      final Future<void> a = sounds.play(1, Layer.field);
      final Future<void> b = sounds.play(2, Layer.field);
      await Future.wait([a, b]);
      expect(played, [4]);
      sounds.enabled = false;
      await sounds.play(1, Layer.ui);
      expect(played, [4]);
    });
  });

  group('Map audit', () {
    test('finds blocked arrivals, cut seams and unreachable objects', () {
      final town = FieldCollision(FieldMap.parse(['#.##', '#..#', '####'], legend));
      final cave = FieldCollision(FieldMap.parse(['####', '#.~.', '####'], legend));
      final audit = MapAudit<String>(
        {'town': town, 'cave': cave},
        links: MapLinks(
          {'town': (4, 3), 'cave': (4, 3), 'field': (4, 3)},
          [(from: 'town', side: Facing.down, low: 0, high: 3, to: 'cave', shift: 0)],
        ),
        portals: {
          'town': [(cell: const Cell(2, 1), to: 'cave', exit: const Cell(0, 0))],
        },
        objects: {
          'cave': {const Cell(3, 1): 'chest'},
          'town': {const Cell(9, 9): 'sign'},
        },
        entries: {
          'town': [const Cell(1, 1)],
        },
      );
      final Set<String> codes = audit.run().map((i) => i.code).toSet();
      expect(codes, containsAll(['arrival', 'cut', 'coordinates']));
      expect(audit.canStop('town', const Cell(2, 1)), isTrue);
    });
  });

  test('A tile puzzle is shuffled, then solved by swaps and rotations', () {
    final puzzle = TilePuzzle(2, random: Random(5));
    expect(puzzle.solved, isFalse);
    for (var i = 0; i < 4; i++) {
      final int at = puzzle.pieces.indexOf(i);
      puzzle
        ..select(at)
        ..select(i);
    }
    for (var i = 0; i < 4; i++) {
      while (puzzle.turns[i] != 0) {
        puzzle.rotate(i);
      }
    }
    expect(puzzle.solved, isTrue);
    expect(TilePuzzle.fromJson(puzzle.toJson()).solved, isTrue);
  });

  test('Gauge colours follow the ratio', () {
    expect(healthColor(.9), const Color(0xff43c893));
    expect(healthColor(.4), const Color(0xffefa434));
    expect(healthColor(.1), const Color(0xffeb5754));
  });

  test('Surface kinds encode their index and roughness', () {
    expect(SurfaceKind.metal.ink, const Color.fromARGB(255, 128, 52, 0));
    expect(Biome.values.length, 8);
  });
}

class _FakeOutput implements MusicOutput<String> {
  _FakeOutput(this.log);
  final List<String> log;
  @override
  Future<void> load(String track, String? previous) async => log.add('load $track');
  @override
  Future<void> pause() async => log.add('pause');
  @override
  Future<void> resume() async => log.add('resume');
  @override
  Future<void> dispose() async => log.add('dispose');
}
