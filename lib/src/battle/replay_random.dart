import 'dart:math';

/// One random draw. [bound] is null for booleans and doubles.
typedef Draw = ({String op, int? bound, Object value});

/// Thrown when a replay requests a different draw than the recording.
class ReplayMismatch implements Exception {
  /// A replay that asked for [requested] at [index] where [expected] was recorded.
  ReplayMismatch(this.index, this.expected, this.requested);

  /// The position of the draw.
  final int index;

  /// The draw recorded, or null past the end.
  final Draw? expected;

  /// The draw the replay asked for.
  final ({String op, int? bound}) requested;
  @override
  String toString() => 'ReplayMismatch at draw $index: expected $expected, requested $requested';
}

/// Records every draw of [source], so a battle can be replayed exactly.
class RecordingRandom implements Random {
  /// Records every draw of [source], a fresh generator by default.
  RecordingRandom([Random? source]) : source = source ?? Random();

  /// The generator that makes the draws.
  final Random source;

  /// The draws made so far.
  final draws = <Draw>[];

  T _record<T extends Object>(String op, int? bound, T value) {
    draws.add((op: op, bound: bound, value: value));
    return value;
  }

  @override
  int nextInt(int max) => _record('int', max, source.nextInt(max));
  @override
  bool nextBool() => _record('bool', null, source.nextBool());
  @override
  double nextDouble() => _record('double', null, source.nextDouble());
}

/// Replays recorded draws. A draw is identified by its operation AND its
/// bound, so a diverging replay fails before the next effect runs.
class ReplayRandom implements Random {
  /// Gives back [draws] in order, failing on any difference.
  ReplayRandom(Iterable<Draw> draws) : draws = List.unmodifiable(draws);

  /// The draws to give back.
  final List<Draw> draws;
  int _next = 0;

  /// Whether every draw was given back.
  bool get finished => _next == draws.length;

  T _replay<T extends Object>(String op, int? bound) {
    final Draw? expected = _next < draws.length ? draws[_next] : null;
    final Object? value = expected?.value;
    if (expected == null || expected.op != op || expected.bound != bound || value is! T || value is int && (value < 0 || value >= bound!)) {
      throw ReplayMismatch(_next, expected, (op: op, bound: bound));
    }
    _next++;
    return value;
  }

  @override
  int nextInt(int max) => _replay('int', max);
  @override
  bool nextBool() => _replay('bool', null);
  @override
  double nextDouble() => _replay('double', null);
}
