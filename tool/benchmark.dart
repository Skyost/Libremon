// Compile to a native executable to avoid measuring JIT warm-up.
// Keep setup outside the timed section, except for catalog construction.
import 'dart:io';

import 'package:libremon/core.dart';

int _checksum = 0;

void measure(String label, int repetitions, int Function() run) {
  final samples = <int>[];
  for (var round = 0; round < 9; round++) {
    final timer = Stopwatch()..start();
    for (var i = 0; i < repetitions; i++) {
      _checksum += run();
    }
    timer.stop();
    if (round >= 2) {
      samples.add(timer.elapsedMicroseconds);
    }
  }
  samples.sort();
  final double median = samples[3] / repetitions / 1000;
  stdout.writeln('${label.padRight(32)} ${median.toStringAsFixed(4)} ms');
}

void main() {
  for (final n in [250, 1000, 4000]) {
    final rules = List<EventRule<int>>.generate(n, (i) => EventRule('rule$i', (Trigger.enter, 'key$i'), (_) {}));
    measure('Build and inspect $n rules', 1, () => EventRouter(rules).inspect((Trigger.enter, 'key7'), 0).length);
  }

  for (final n in [8, 25, 100, 300]) {
    final crowd = Wanderers<int>();
    for (var i = 0; i < n; i++) {
      crowd.add(Wanderer(i, Cell(2 * i, 0), rangeX: 1, rangeY: 100000, behavior: WanderBehavior.sentry, facing: Facing.down));
    }
    measure('Move $n actors together', n < 100 ? 200 : 10, () {
      for (final Wanderer<int> actor in crowd.all) {
        actor
          ..from = null
          ..wait = 0;
      }
      var calls = 0;
      crowd.tick(
        1 / 60,
        canEnter: (_, _, to) {
          calls++;
          return crowd.at(to) == null;
        },
      );
      return calls;
    });
  }

  for (final n in [16, 24, 32]) {
    final map = FieldMap(n, n, List.filled(n * n, Surface.floor));
    final finder = GridPathfinder(FieldCollision(map));
    final Cell goal = Cell(n - 1, n - 1);
    final traffic = CellReservations()..reserve(List.generate(n, (i) => Cell(i, 0)));
    measure('Path on $n x $n', 5, () => finder.path(const Cell(0, 0), goal)!.length);
    measure('Path with traffic on $n x $n', 2, () => finder.path(const Cell(0, 1), goal, reservations: traffic)!.length);
  }

  for (final count in [10, 100]) {
    final data = <String, Object?>{for (var i = 0; i < count; i++) 'stat$i': 5};
    measure('Log 1000 events, $count fields', 1, () {
      final engine = ReactionEngine<int>();
      final journal = BattleJournal({})..attach(engine, encode: (e) => {'v': e}, snapshot: () => Map.of(data));
      for (var i = 0; i < 1000; i++) {
        engine.run(i, (_) {
          data['stat0'] = i;
        });
      }
      return journal.rows.length;
    });
  }
  stdout.writeln('Checksum $_checksum');
}
