// Run directly on the Dart VM or compile to a native executable.
import 'dart:io';
import 'dart:math';

import 'package:libremon/core.dart';

enum Action { jab, swing }

typedef Duel = ({int hero, int rival, int defense});

Duel turn(Duel s, Action action, Random random) {
  final int power = action == Action.jab ? 6 : random.nextInt(13);
  final int remaining = max(0, s.rival - max<int>(1, power - s.defense));
  return (
    hero: remaining == 0 ? s.hero : max(0, s.hero - 2 - random.nextInt(7)),
    rival: remaining,
    defense: s.defense,
  );
}

bool finished(Duel s) => s.hero == 0 || s.rival == 0;

void main(List<String> args) {
  final int count = args.isEmpty ? 10000 : int.parse(args.single);
  if (count < 1) {
    throw ArgumentError('Provide a positive number of battles');
  }
  final random = Random(87);
  final ai = BattleSimulation<Duel, Action>(
    copy: (s) => s, // Records of integers are immutable.
    resolve: turn,
    finished: finished,
    nextAction: (s, r) => Action.jab,
    evaluate: (s) => (s.hero - s.rival).toDouble(),
  );
  int wins = 0;
  int turns = 0;
  for (var i = 0; i < count; i++) {
    Duel state = (hero: 28, rival: 20 + random.nextInt(13), defense: random.nextInt(4));
    while (!finished(state)) {
      final List<ActionScore<Action>> choices = ai.rank(state, Action.values, trials: 4, depth: 2, seed: i + turns);
      state = turn(state, choices.first.action, random);
      turns++;
    }
    if (state.hero > 0) {
      wins++;
    }
  }
  stdout.writeln('$count battles, $turns turns, $wins wins');
}
