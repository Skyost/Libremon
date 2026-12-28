import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/actors/walk_cycle.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/grid.dart';

/// A companion walking one cell behind a leader.
///
/// Call [step] when the leader starts a step and update [progress] as it
/// moves. The follower takes the leader's previous cell. When the leader
/// walks back into the follower's cell, they pass each other on the open
/// side, or share the lane, without changing the logical cells.
class FollowerTrail {
  /// Start both actors together until the leader takes a step.
  FollowerTrail(
    Cell start, {
    this.facing = Facing.down,
    this.cellSize = const Size.square(defaultTileSize * 1.0),
  }) : leader = start,
       previous = start,
       trail = start {
    if (cellSize.isEmpty || !cellSize.isFinite) {
      throw ArgumentError.value(cellSize);
    }
  }

  /// In the same projected world units as the foot-position callback.
  final Size cellSize;

  /// Destination of the leader's current step.
  Cell leader;

  /// Cell vacated by the leader and targeted by the follower.
  Cell previous;

  /// Follower's starting cell for this step.
  Cell trail;

  /// Direction of the leader's last step.
  Facing facing;

  /// Fraction of the current step already completed.
  double progress = 1;
  ({Offset leader, Offset follower}) _passing = _straight;
  static const ({Offset leader, Offset follower}) _straight = (leader: Offset.zero, follower: Offset.zero);

  /// True until both actors have reached their destination.
  bool get moving => progress < 1;

  /// The leader steps from its cell to [to]. [free] tells whether a side
  /// cell can host the passing manoeuvre.
  void step(Cell to, {required Facing facing, bool Function(Cell)? free}) {
    trail = previous;
    previous = leader;
    leader = to;
    this.facing = facing;
    progress = 0;
    _passing = trail == leader && free != null ? _lane(facing, free) : _straight;
  }

  /// Puts both characters on [cell], for example after a warp.
  void reset(Cell cell, {Facing? facing}) {
    leader = previous = trail = cell;
    if (facing != null) {
      this.facing = facing;
    }
    progress = 1;
    _passing = _straight;
  }

  ({Offset leader, Offset follower}) _lane(Facing face, bool Function(Cell) free) {
    final List<Facing> sides = face.x == 0 ? const [Facing.right, Facing.left] : const [Facing.up, Facing.down];
    for (final side in sides) {
      if (free(previous + side.delta) && free(leader + side.delta)) {
        return (
          leader: Offset.zero,
          follower: Offset(
            side.x * cellSize.width * (13 / 16),
            side.y * cellSize.height * (15 / 16),
          ),
        );
      }
    }
    // In single file, share the width of the lane. In a horizontal aisle
    // the usually smaller follower passes in front.
    final double halfLane = cellSize.width * (11 / 32);
    return face.x == 0 ? (leader: Offset(-halfLane, 0), follower: Offset(halfLane, 0)) : (leader: Offset(0, -cellSize.height * (23 / 32)), follower: Offset.zero);
  }

  Offset _detour(Offset delta) => progress <= 0 || progress >= 1 || delta == Offset.zero ? Offset.zero : delta * sin(pi * progress);

  /// Ground positions, given the ground point of a cell.
  Offset leaderAt(Offset Function(Cell) foot) => Offset.lerp(foot(previous), foot(leader), progress)! + _detour(_passing.leader);

  /// Interpolated companion contact point, including any passing detour.
  Offset followerAt(Offset Function(Cell) foot) => Offset.lerp(foot(trail), foot(previous), progress)! + _detour(_passing.follower);

  /// The follower looks where it walks, or towards the leader at rest.
  Facing get followerFacing => moving && trail != previous ? heading(trail, previous, facing) : heading(previous, leader, facing);
}
