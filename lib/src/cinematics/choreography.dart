import 'dart:math';

import 'package:libremon/src/cinematics/stage_walk.dart';
import 'package:libremon/src/field/facing.dart';

/// One timed action in a choreography.
typedef StageCue<T> = ({T action, Cell from, Cell to, Facing face, double start, double end});

/// Parallel tracks separated by barriers. The next phase starts when
/// every participant has finished, plus an optional gap in seconds.
class Choreography<A extends Object, T extends Object> {
  /// Resolve distances and individual action lengths with the game's own rules.
  Choreography(
    Map<A, Cell> starts,
    Iterable<Map<A, List<(T, Facing, int)>>> phases, {
    required double Function(T) seconds,
    required int Function(T) distance,
    double delay = 0,
    double gap = 0,
    double tail = 0,
  }) {
    if ([delay, gap, tail].any((d) => !d.isFinite || d < 0)) {
      throw ArgumentError('Invalid timing');
    }
    double clock = delay;
    final tracks = <A, List<StageCue<T>>>{};
    for (final Map<A, List<(T, Facing, int)>> phase in phases) {
      phaseStarts.add(clock);
      double next = clock;
      for (final MapEntry<A, List<(T, Facing, int)>> entry in phase.entries) {
        final Cell start = starts[entry.key] ?? (throw ArgumentError('Unknown actor'));
        final List<StageCue<T>> path = tracks[entry.key] ??= [];
        double time = clock;
        for (final (action, face, count) in entry.value) {
          final double length = seconds(action);
          if (!length.isFinite || length <= 0 || count < 0) {
            throw ArgumentError('Invalid action');
          }
          for (var i = 0; i < count; i++) {
            final Cell from = path.isEmpty ? start : path.last.to;
            final Cell to = from + face.delta * distance(action);
            path.add((action: action, from: from, to: to, face: face, start: time, end: time + length));
            time += length;
          }
        }
        next = max(next, time);
      }
      phaseEnds.add(next);
      clock = next + gap;
    }
    duration = clock + tail;
    for (final MapEntry<A, List<StageCue<T>>> entry in tracks.entries) {
      if (entry.value.isNotEmpty) {
        walks[entry.key] = _Track<T>(entry.value);
      }
    }
  }

  /// Start time of each group of parallel actions.
  final phaseStarts = <double>[];

  /// Synchronization barriers before each gap.
  final phaseEnds = <double>[];

  /// Total playback length including intro and tail.
  late final double duration;

  /// Tracks in the form accepted by a stage.
  final walks = <A, StageWalk>{};

  /// Current or upcoming action, including its start time. Null after the last action.
  StageCue<T>? cue(A actor, double age) => (walks[actor] as _Track<T>?)?.cue(age);
}

class _Track<T> extends StageWalk {
  _Track(this.steps) : super([steps.first.from], steps.last.face);
  final List<StageCue<T>> steps;
  @override
  double get duration => steps.last.end;
  StageCue<T>? cue(double age) => steps.where((step) => step.end > age).firstOrNull;
  @override
  StagePose at(double time) {
    var alternate = false;
    StagePose last = StagePose.still(cells.first, steps.first.face);
    for (final StageCue<T> step in steps) {
      if (time < step.start) {
        return last;
      }
      if (time < step.end) {
        if (step.from == step.to) {
          return StagePose.still(step.from, step.face);
        }
        return StagePose(step.from, step.to, step.face, (time - step.start) / (step.end - step.start), alternate);
      }
      if (step.from != step.to) {
        alternate = !alternate;
      }
      last = StagePose.still(step.to, step.face);
    }
    return last;
  }
}
