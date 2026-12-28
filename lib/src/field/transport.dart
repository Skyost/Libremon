import 'package:libremon/src/cinematics/stage_walk.dart';
import 'package:libremon/src/field/facing.dart';

/// Bidirectional rails. Switches select the destination at boarding time.
class RailNetwork<K extends Object> {
  /// Each edge lists all turns, including both stops.
  RailNetwork(Map<(K, K), List<Cell>> rails) {
    for (final MapEntry<(K, K), List<Cell>> entry in rails.entries) {
      final (K a, K b) = entry.key;
      final List<Cell> path = entry.value;
      if (a == b || path.length < 2 || _routes.containsKey((b, a))) {
        throw ArgumentError('Invalid rail $a to $b');
      }
      void stop(K id, Cell at) {
        if ((_stops[id] ??= at) != at) {
          throw ArgumentError('Inconsistent stop $id');
        }
      }

      stop(a, path.first);
      stop(b, path.last);
      _routes[(a, b)] = List.unmodifiable(path);
      _routes[(b, a)] = List.unmodifiable(path.reversed);
    }
  }
  final _stops = <K, Cell>{};
  final _routes = <(K, K), List<Cell>>{};

  /// Platform anchors by identifier.
  Map<K, Cell> get stops => Map.unmodifiable(_stops);

  /// Freeze the route for the trip. Only occupied platforms can be boarded.
  (K, List<Cell>)? board(Cell at, Iterable<K> parked, K? Function(K) select) {
    for (final K departure in parked) {
      if (_stops[departure] != at) {
        continue;
      }
      final K? destination = select(departure);
      if (destination == null) {
        return null;
      }
      final List<Cell>? path = _routes[(departure, destination)];
      if (path == null) {
        throw StateError('No such rail');
      }
      return (destination, path);
    }
    return null;
  }

  /// Next stop on a platform that can reverse or pivot at each waypoint.
  static Cell? next(Iterable<List<Cell>> paths, Cell at, Facing direction) {
    for (final List<Cell> path in paths) {
      final int i = path.indexOf(at);
      if (i < 0) {
        continue;
      }
      for (final int j in [i - 1, i + 1]) {
        if (j < 0 || j >= path.length) {
          continue;
        }
        final Cell delta = path[j] - at;
        if (delta.x.sign == direction.x && delta.y.sign == direction.y) {
          return path[j];
        }
      }
    }
    return null;
  }
}

/// One clock for both the platform and passenger, including boarding and exit.
class PlatformRide extends StageWalk {
  /// Travel time is proportional to rail length. The platform stays at the
  /// station while the passenger walks the optional first and last steps.
  PlatformRide(List<Cell> path, Facing face, {this.boardFrom, this.exitAt, double pace = .16, this.step = .19}) : route = List.unmodifiable(path), super(path.take(1).toList(), face, pace: pace) {
    if (path.length < 2 || !step.isFinite || step <= 0) {
      throw ArgumentError('Invalid ride');
    }
    times.add(boardFrom == null ? 0 : step);
    for (int i = 1; i < path.length; i++) {
      final double distance = path[i - 1].distanceTo(path[i]);
      if (distance == 0) {
        throw ArgumentError('Repeated stop');
      }
      times.add(times.last + pace * distance);
    }
    cells
      ..clear()
      ..addAll([?boardFrom, ...path, ?exitAt]);
  }

  /// Platform path, excluding pedestrian steps.
  final List<Cell> route;

  /// Arrival times along the route.
  final times = <double>[];

  /// Optional start before boarding.
  final Cell? boardFrom;

  /// Optional passenger destination after disembarking.
  final Cell? exitAt;

  /// Duration of each walking step.
  final double step;
  @override
  double get duration => times.last + (exitAt == null ? 0 : step);

  /// Platform pose, excluding the moving passenger during boarding and exit.
  StagePose platform(double time) {
    if (time < times.first) {
      return StagePose.still(route.first, facing);
    }
    for (int i = 1; i < route.length; i++) {
      if (time < times[i]) {
        return StagePose(route[i - 1], route[i], facing, (time - times[i - 1]) / (times[i] - times[i - 1]), false);
      }
    }
    return StagePose.still(route.last, facing);
  }

  @override
  StagePose at(double time) {
    if (boardFrom != null && time < times.first) {
      return StagePose(boardFrom!, route.first, facing, (time / step).clamp(0, 1), true);
    }
    if (exitAt != null && time >= times.last && time < duration) {
      return StagePose(route.last, exitAt!, facing, (time - times.last) / step, true);
    }
    if (time >= duration) {
      return StagePose.still(cells.last, facing);
    }
    return platform(time);
  }
}
