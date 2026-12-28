import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';

void main() {
  test('Targeted paths are as short as exhaustive searches with ice, walls and timed arrivals', () {
    final random = Random(158);
    const Cell start = Cell(0, 0);
    const Cell goal = Cell(6, 5);
    for (var i = 0; i < 120; i++) {
      final List<Surface> cells = List.generate(
        42,
        (_) => switch (random.nextInt(6)) {
          0 => Surface.wall,
          1 => Surface.ice,
          _ => Surface.floor,
        },
      );
      cells.first = cells.last = Surface.floor;
      final paths = GridPathfinder(FieldCollision(FieldMap(7, 6, cells)));
      final other = CellReservations()..reserve([for (var x = 6; x >= 0; x--) Cell(x, 2)]);
      final CellReservations? reservations = i.isEven ? other : null;
      final int? limit = i % 3 == 0 ? 11 : null;
      final List<Cell>? best = paths.search(start, (cell) => cell == goal, reservations: reservations, maxSteps: limit);
      final List<Cell>? route = paths.path(start, goal, reservations: reservations, maxSteps: limit);
      expect(route?.length, best?.length, reason: 'map $i');
      if (route != null && reservations != null) {
        expect(reservations.reserve(route), isTrue);
      }
    }
  });

  test('Shared occupants keep declaration order across edits, multiple owners and replacement', () {
    const Cell here = Cell(1, 1);
    const Cell there = Cell(2, 1);
    final first = Wanderer<int>(1, here);
    final second = Wanderer<int>(2, here);
    final third = Wanderer<int>(3, here);
    final group = Wanderers<int>()
      ..add(first)
      ..add(second)
      ..add(third);
    final other = Wanderers<int>()
      ..add(second)
      ..add(first);
    first
      ..from = here
      ..cell = there;
    expect(group.at(here), same(first));
    expect(other.at(here), same(second));
    first.from = null;
    group.add(Wanderer<int>(2, there));
    expect(group.at(here), same(third));
    expect(group.at(there), same(first));
    other.clear();
    first.cell = here;
    expect(group.at(here), same(first));
    expect(group.at(there)?.id, 2);
    expect(other.at(here), isNull);
  });

  test('Exact and wildcard rules keep priority and declaration order across buckets', () {
    final router = EventRouter<int>([
      EventRule('all', (Trigger.enter, '*'), (_) {}),
      EventRule('town', (Trigger.enter, 'town'), (_) {}),
      EventRule('other', (Trigger.enter, 'road'), (_) {}),
      EventRule('last', (Trigger.enter, '*'), (_) {}),
      EventRule('first', (Trigger.enter, 'town'), (_) {}, priority: 2),
    ]);
    Iterable<String> ids(String name) => router.inspect((Trigger.enter, name), 0).map((check) => check.id);
    expect(ids('town'), ['first', 'all', 'town', 'last']);
    expect(ids('elsewhere'), ['all', 'last']);
    expect(ids('*'), ['all', 'last']);
  });

  test('Listener edits are visible to nested events without modifying the current dispatch', () {
    final engine = ReactionEngine<int>();
    final log = <int>[];
    void second(int event, ReactionFrame<int> frame) => log.add(event);
    engine
      ..listen((event, frame) {
        if (event == 1) {
          engine
            ..unlisten(second)
            ..emit(2);
        }
      })
      ..listen(second)
      ..emit(1);
    expect(log, [1]);
  });

  test('A battle still records JSON type changes and reports nested divergence', () {
    final engine = ReactionEngine<int>();
    num value = 1;
    final journal = BattleJournal({})..attach(engine, encode: (e) => {'value': e}, snapshot: () => {'hp': value});
    engine.run(0, (_) => value = 1.0);
    expect(journal.rows.last['field'], 'hp');
    expect(
      journalDifference(
        {
          'hp': [4, 3],
        },
        {
          'hp': [4, 2],
        },
        'row',
      ),
      'row.hp[1]',
    );
  });

  test('Reflections span bin boundaries, negative positions and multiple maps', () {
    final water = ReflectionRows()
      ..add(const Rect.fromLTWH(0, 80, 10, 4))
      ..add(const Rect.fromLTWH(-3, -64, 10, 140))
      ..add(Rect.zero);
    expect(water.length, 2);
    expect(water.clipFor(const Rect.fromLTWH(1, 70, 5, 15))!.getBounds(), const Rect.fromLTRB(-3, -64, 10, 84));
    expect(water.clipFor(const Rect.fromLTWH(10, -5, 1, 1)), isNull);
    water.clear();
    expect(water.isEmpty, isTrue);
  });

  test('A failed painter cannot leave stale layers for the next frame', () {
    final layers = FieldLayers()..add(1, () => throw StateError('paint'));
    expect(layers.draw, throwsStateError);
    expect(layers.draw, returnsNormally);
  });
}
