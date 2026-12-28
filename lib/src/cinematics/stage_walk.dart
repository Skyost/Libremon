import 'dart:math';

import 'package:libremon/src/field/facing.dart';

/// Where a staged character stands at a given time.
class StagePose {
  /// A character between [from] and [to], [progress] of the way.
  const StagePose(this.from, this.to, this.facing, this.progress, this.alternate);

  /// A character standing still.
  const StagePose.still(Cell at, Facing facing) : this(at, at, facing, 1, false);

  /// The step in progress, from [from] to [to].
  final Cell from;

  /// Where the step ends.
  final Cell to;

  /// The direction it faces.
  final Facing facing;

  /// How far along the step it is, from 0 to 1.
  final double progress;

  /// Which foot leads, for [WalkCycle.frame].
  final bool alternate;

  /// Whether it is between two cells.
  bool get moving => from != to;
}

/// A scripted walk along straight segments, for cutscenes.
///
/// A staged walk is pure presentation: it never takes real steps, so it
/// cannot start encounters, trigger doors or move followers. Only commit the
/// final cell once the scene is over.
class StageWalk {
  /// A walk through [turns], ending facing [facing].
  StageWalk(
    List<Cell> turns,
    this.facing, {
    this.delay = 0,
    this.pace = .16,
    this.before,
    this.leftFirst = false,
  }) {
    if (turns.isEmpty || !pace.isFinite || pace <= 0 || !delay.isFinite || delay < 0) {
      throw ArgumentError('A walk needs a start, a positive pace and a non-negative delay');
    }
    cells.add(turns.first);
    for (final Cell end in turns.skip(1)) {
      final Point<int> delta = end - cells.last;
      if (delta.x != 0 && delta.y != 0) {
        throw ArgumentError('Diagonal step towards $end');
      }
      final Point<int> step = Cell(delta.x.sign, delta.y.sign);
      while (cells.last != end) {
        cells.add(cells.last + step);
      }
    }
  }

  /// A reserved path includes the starting cell and one cell per tick.
  /// A repeated cell keeps the actor still for the whole tick.
  factory StageWalk.timed(List<Cell> path, Facing facing, {Facing? before, double pace = .16}) {
    if (path.isEmpty) {
      throw ArgumentError('Empty route');
    }
    final walk = StageWalk([path.first], facing, before: before, pace: pace);
    for (final Cell cell in path.skip(1)) {
      if (walk.cells.last.squaredDistanceTo(cell) > 1) {
        throw ArgumentError('Route skips a cell');
      }
      walk.cells.add(cell);
    }
    return walk;
  }

  /// Every cell crossed, in order.
  final cells = <Cell>[];

  /// The direction faced at the end.
  final Facing facing;

  /// The direction faced while waiting for [delay] to pass.
  final Facing? before;

  /// Seconds before the first step, and seconds per step.
  final double delay;

  /// Seconds per step.
  final double pace;

  /// Whether the first step starts with the left foot.
  final bool leftFirst;

  /// Seconds from the start to the last cell.
  double get duration => delay + (cells.length - 1) * pace;

  /// The pose at [time] seconds.
  StagePose at(double time) {
    if (time >= duration) {
      return StagePose.still(cells.last, facing);
    }
    if (time < delay) {
      return StagePose.still(cells.first, before ?? facing);
    }
    final double frame = (time - delay) / pace;
    final int n = frame.floor();
    if (n >= cells.length - 1) {
      return StagePose.still(cells.last, facing);
    }
    final Cell a = cells[n];
    final Cell b = cells[n + 1];
    if (a == b) {
      var i = n;
      while (i > 0 && cells[i - 1] == a) {
        i--;
      }
      final Facing look = i == 0 ? before ?? facing : Facing.values.firstWhere((f) => cells[i - 1] + f.delta == a);
      return StagePose.still(a, look);
    }
    final Facing direction = Facing.values.firstWhere((f) => a + f.delta == b);
    return StagePose(a, b, direction, frame - n, n.isOdd != leftFirst);
  }

  /// The same walk one cell behind, starting from [from]: a companion
  /// following the walker.
  StageWalk behind(Cell from) {
    final Facing look = cells.length > 1 && cells[cells.length - 2] != cells.last ? Facing.values.firstWhere((d) => cells[cells.length - 2] + d.delta == cells.last) : facing;
    final follower = StageWalk(
      [from, if (cells.length > 1) cells.first],
      look,
      pace: pace,
      leftFirst: leftFirst,
      delay: delay,
      before: before,
    );
    // The path is already expanded. Preserve time spent waiting for a cell.
    if (cells.length > 2) {
      follower.cells.addAll(cells.getRange(1, cells.length - 1));
    }
    return follower;
  }
}

/// A character turning in place, one direction every [pace] seconds,
/// without advancing its walking frames.
class StageTurns extends StageWalk {
  /// Turns on the spot at [at] through [directions].
  StageTurns(Cell at, this.directions, {super.pace = .1}) : super([at], directions.last);

  /// The directions faced in turn.
  final List<Facing> directions;

  @override
  double get duration => directions.length * pace;

  @override
  StagePose at(double time) => StagePose.still(
    cells.first,
    directions[(time / pace).floor().clamp(0, directions.length - 1)],
  );
}

/// Several staged walks played together, keyed by character.
class StageScene<T> {
  /// Walks played together, lasting at least [seconds].
  StageScene(this.walks, {double seconds = 0}) : duration = walks.values.fold(seconds, (longest, walk) => max(longest, walk.duration));

  /// The walk of each character.
  final Map<T, StageWalk> walks;

  /// Seconds until the scene ends.
  final double duration;

  /// Seconds played so far.
  double age = 0;

  /// Whether every walk is over.
  bool get finished => age >= duration;

  /// The share of the scene played, from 0 to 1.
  double get progress => duration == 0 ? 1 : (age / duration).clamp(0, 1);

  /// The pose of [who], or null when it does not take part.
  StagePose? pose(T who) => walks[who]?.at(age);

  /// Advances the scene. Returns true when it just finished.
  bool tick(double dt) {
    if (finished) {
      return false;
    }
    age = min(duration, age + dt);
    return finished;
  }
}
