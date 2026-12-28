import 'dart:math';

import 'package:libremon/src/actors/walk_cycle.dart';
import 'package:libremon/src/camera/camera_rig.dart';
import 'package:libremon/src/cinematics/choreography.dart';
import 'package:libremon/src/cinematics/sequence.dart';
import 'package:libremon/src/cinematics/stage_timeline.dart';
import 'package:libremon/src/cinematics/stage_walk.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/pathfinding.dart';

/// Temporary cast, routes and camera for a cutscene. Keep these positions
/// separate from gameplay until committing the finished scene.
class StoryStage<A extends Object> {
  /// Build an empty cast with optional camera control.
  /// [isCurrent] invalidates outstanding continuations when the host changes scene.
  StoryStage(this.paths, {this.camera, bool Function()? isCurrent}) : _sequence = Sequence(isCurrent: isCurrent);

  /// Planner used by approach, escort and group movement.
  final GridPathfinder paths;

  /// Rig driven by this stage during playback.
  final CameraRig? camera;
  final _cast = <A, StagePose>{};
  final Sequence _sequence;
  StageScene<A>? _active;
  StageTimeline? _timeline;
  Continue? _advance;
  double _cameraTime = 0;
  Continue? _cameraDone;
  bool _playing = false;

  /// True even while a beat is waiting for input.
  bool get playing => _playing && (_sequence.isCurrent?.call() ?? true);

  /// Snapshot of each actor's last settled cell.
  Map<A, Cell> get positions => {for (final e in _cast.entries) e.key: e.value.to};

  /// Interpolated step or resting pose for the current frame.
  StagePose pose(A id) => _active?.pose(id) ?? _cast[id] ?? (throw StateError('Unknown actor $id'));

  /// Register an actor in a distinct cell inside the map.
  void enter(A id, Cell at, Facing facing) {
    if (_cast.containsKey(id) || positions.containsValue(at) || !paths.collision.map.contains(at)) {
      throw ArgumentError('Duplicate actor or unavailable cell');
    }
    _cast[id] = StagePose.still(at, facing);
  }

  /// Remove an actor between choreographies.
  void leave(A id) {
    if (_active?.walks.containsKey(id) ?? false) {
      throw StateError('Actor is moving');
    }
    _cast.remove(id);
  }

  /// Replace the previous performance and run the beats in order.
  void play(Iterable<Beat> beats, {Continue? then}) {
    cancel();
    _playing = true;
    try {
      _sequence.play(
        beats.map(_guard),
        then: () {
          _playing = false;
          then?.call();
        },
      );
    } catch (_) {
      cancel();
      rethrow;
    }
  }

  // A later beat can start from tick() or a dialogue callback long after
  // play() returned. Release the stage on failure in either case.
  Beat _guard(Beat beat) => (next) {
    try {
      beat(next);
    } catch (_) {
      cancel();
      rethrow;
    }
  };

  /// Invalidate outstanding dialogue callbacks and discard unfinished moves.
  void cancel() {
    _sequence.cancel();
    _timeline?.cancel();
    _timeline = null;
    _active = null;
    _advance = null;
    if (_cameraDone != null) {
      camera!.stop();
    }
    _cameraDone = null;
    _playing = false;
  }

  /// Animate an authored choreography. Use [move] for collision-aware routes.
  Beat perform(Map<A, StageWalk> walks, {double seconds = 0, Iterable<StageMarker> markers = const []}) => (next) {
    if (_active != null) {
      throw StateError('Combine concurrent actors into one choreography');
    }
    if (!seconds.isFinite || seconds < 0) {
      throw ArgumentError.value(seconds);
    }
    for (final MapEntry<A, StageWalk> e in walks.entries) {
      if (pose(e.key).to != e.value.cells.first) {
        throw StateError('Wrong start for ${e.key}');
      }
    }
    final timeline = StageTimeline(markers);
    _timeline = timeline;
    final scene = StageScene<A>(Map.unmodifiable(walks), seconds: max(seconds, timeline.duration));
    _active = scene;
    _advance = next;
    timeline.through(0);
    if (_active == scene && scene.finished) {
      _settle();
    }
  };

  void _settle() {
    final StageScene<A> scene = _active!;
    for (final MapEntry<A, StageWalk> entry in scene.walks.entries) {
      _cast[entry.key] = entry.value.at(scene.duration);
    }
    _timeline = null;
    final Continue next = _advance!;
    _active = null;
    _advance = null;
    next();
  }

  /// Play repeated actions on synchronized tracks as a single cancellable beat.
  Beat choreograph<T extends Object>(Choreography<A, T> score, {Iterable<StageMarker> markers = const []}) => perform(score.walks, seconds: score.duration, markers: markers);

  /// Hold the current poses for a duration in seconds.
  Beat pause(double seconds) => perform({}, seconds: seconds);

  /// Face each direction in order without moving to a new cell.
  Beat turn(A actor, List<Facing> directions, {double pace = .12}) =>
      (next) => perform({actor: StageTurns(pose(actor).to, directions, pace: pace)})(next);

  void _walk(Map<A, List<Cell>> routes, Map<A, Facing> facing, double pace, Continue next) {
    final walks = <A, StageWalk>{};
    for (final MapEntry<A, List<Cell>> e in routes.entries) {
      final List<Cell> route = e.value;
      Facing look = pose(e.key).facing;
      for (var i = 1; i < route.length; i++) {
        look = heading(route[i - 1], route[i], look);
      }
      walks[e.key] = StageWalk.timed(
        route,
        facing[e.key] ?? look,
        pace: pace,
        before: pose(e.key).facing,
      );
    }
    perform(walks)(next);
  }

  /// All actors start on the same beat. Non-participants block their cells.
  Beat move(
    Map<A, Cell> goals, {
    Map<A, Facing>? facing,
    Set<Cell> avoid = const {},
    double pace = .16,
  }) => (next) {
    final Map<A, List<Cell>>? routes = paths.plan(positions, goals, avoid: avoid);
    if (routes == null) {
      throw StateError('No safe route for $goals');
    }
    _walk(routes, facing ?? {}, pace, next);
  };

  /// Stop at the nearest reachable side of the target and face them.
  Beat approach(A actor, A target, {Set<Cell> avoid = const {}, double pace = .16}) => (next) {
    if (actor == target) {
      throw ArgumentError('An actor cannot approach itself');
    }
    final Cell at = pose(target).to;
    final List<Cell>? route = paths.search(
      pose(actor).to,
      (p) => p.squaredDistanceTo(at) == 1,
      avoid: {
        ...avoid,
        for (final e in positions.entries)
          if (e.key != actor) e.value,
      },
    );
    if (route == null) {
      throw StateError('Cannot approach $target');
    }
    _walk({actor: route}, {actor: heading(route.last, at, pose(actor).facing)}, pace, next);
  };

  /// Lead a companion one tick behind. Both paths use the same pace.
  Beat escort(A leader, A companion, Cell to, {Set<Cell> avoid = const {}, double pace = .16}) => (next) {
    final Cell start = pose(leader).to;
    final Cell behind = pose(companion).to;
    if (!paths.collision.canEnter(behind, start, water: paths.water)) {
      throw StateError('Companion must start beside the leader');
    }
    final List<Cell>? path = paths.path(
      start,
      to,
      avoid: {
        ...avoid,
        for (final e in positions.entries)
          if (e.key != leader) e.value,
      },
    );
    if (path == null) {
      throw StateError('Cannot reach $to with companion');
    }
    final List<Cell> tail = [behind, ...path.take(path.length - 1)];
    _walk(
      {leader: path, companion: tail},
      {companion: heading(tail.last, to, pose(companion).facing)},
      pace,
      next,
    );
  };

  /// Can run alongside a choreography using Sequence.parallel.
  Beat pan(CameraPoint center, {double seconds = .4, double? zoom}) => (next) {
    if (camera == null || _cameraDone != null) {
      throw StateError('Camera unavailable');
    }
    camera!.pan(center, seconds: seconds, zoom: zoom);
    if (seconds == 0) {
      return next();
    }
    _cameraTime = seconds;
    _cameraDone = next;
  };

  /// Owns the rig's clock during playback. Drain leftover time into the next
  /// beat before returning, even if a low frame rate crosses multiple beats.
  void tick(double dt) {
    if (!dt.isFinite || dt < 0) {
      throw ArgumentError.value(dt);
    }
    var remaining = dt;
    while (remaining > 0 && playing) {
      final StageScene<A>? scene = _active;
      final Continue? cameraDone = _cameraDone;
      if (scene == null && cameraDone == null) {
        camera?.tick(remaining);
        break;
      }
      var delta = remaining;
      if (scene != null) {
        delta = min(delta, scene.duration - scene.age);
        if (_timeline?.next case final double mark) {
          delta = min(delta, mark - scene.age);
        }
      }
      if (cameraDone != null) {
        delta = min(delta, _cameraTime);
      }
      remaining -= delta;
      if (cameraDone != null) {
        _cameraTime -= delta;
      }
      final bool finished = scene?.tick(delta) ?? false;
      camera?.tick(delta);
      if (scene != null) {
        try {
          _timeline?.through(scene.age);
        } catch (_) {
          cancel();
          rethrow;
        }
      }
      if (finished && _active == scene) {
        _settle();
      }
      if (cameraDone != null && _cameraDone == cameraDone && _cameraTime <= 0) {
        _cameraDone = null;
        cameraDone();
      }
    }
  }
}
