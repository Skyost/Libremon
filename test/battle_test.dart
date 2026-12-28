import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  test('Reactions run depth first, after their cause and its listeners', () {
    final engine = ReactionEngine<String>();
    final log = <String>[];
    engine.observe((r) => log.add('${r.event}#${r.id}<${r.cause}'));
    engine.listen((event, frame) {
      if (event == 'hit') {
        frame.react('berry', (_) => log.add('heal'));
      }
    });
    engine.run('attack', (frame) {
      frame.react('hit', (inner) => inner.react('faint'));
      frame.react('recoil');
      log.add('damage');
    });
    expect(log, [
      'attack#1<null',
      'damage',
      'hit#2<1',
      'faint#3<2',
      'berry#4<2',
      'heal',
      'recoil#5<1',
    ]);
  });

  test('An endless chain of reactions is stopped', () {
    final engine = ReactionEngine<int>(maxDepth: 8);
    engine.listen((n, frame) => frame.react(n + 1));
    expect(() => engine.emit(0), throwsStateError);
    expect(engine.current, isNull);
  });

  test('A recorded battle replays exactly and detects divergence', () {
    final recorder = RecordingRandom(Random(4));
    final List<int> rolls = [recorder.nextInt(100), recorder.nextInt(16)];
    final bool coin = recorder.nextBool();
    final replay = ReplayRandom(recorder.draws);
    expect([replay.nextInt(100), replay.nextInt(16)], rolls);
    expect(replay.nextBool(), coin);
    expect(replay.finished, isTrue);
    final wrong = ReplayRandom(recorder.draws);
    expect(() => wrong.nextInt(99), throwsA(isA<ReplayMismatch>()));
  });

  test('Priority beats speed and ties are random', () {
    final actions = [('slow', 0, 10), ('fast', 0, 90), ('quick', 1, 5)];
    expect(turnOrder(actions, priority: (a) => a.$2, speed: (a) => a.$3, random: Random(1)), [
      ('quick', 1, 5),
      ('fast', 0, 90),
      ('slow', 0, 10),
    ]);
    final Set<String> firsts = {
      for (var seed = 0; seed < 20; seed++) turnOrder(['a', 'b'], priority: (_) => 0, speed: (_) => 1, random: Random(seed)).first,
    };
    expect(firsts, {'a', 'b'});
  });

  test('Type multipliers combine over several defending types', () {
    const chart = TypeChart<String>({('flame', 'leaf'): 2, ('flame', 'stone'): .5});
    expect(chart.effectiveness('flame', ['leaf', 'stone']), 1);
    expect(chart.effectiveness('flame', ['leaf']), 2);
    expect(chart.against('leaf', 'flame'), 1);
  });
}
