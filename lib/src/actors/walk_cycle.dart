import 'dart:math';

import 'package:libremon/src/field/facing.dart';

/// Frame indices of a character sheet: one row of [framesPerDirection]
/// frames per direction, in [directionOrder], then the running rows.
/// Frame 0 of each row is the neutral pose, 1 and 3 the two strides.
class WalkCycle {
  /// The layout of a character sheet.
  const WalkCycle({
    this.directionOrder = const [Facing.up, Facing.down, Facing.left, Facing.right],
    this.framesPerDirection = 4,
    this.stepStart = .16,
    this.stepEnd = .8,
  });

  /// The facing of each row of the sheet, from the top.
  final List<Facing> directionOrder;

  /// Frames in each row.
  final int framesPerDirection;

  /// Part of a step during which a foot is raised.
  final double stepStart;

  /// Where the raised part of a step ends, as a share of the step.
  final double stepEnd;

  /// The row of the sheet for [facing].
  int row(Facing facing) => directionOrder.indexOf(facing);

  /// The frame for a step at [progress], from 0 to 1. Alternate [alternate]
  /// on every step so the feet take turns. The pose is neutral at rest,
  /// including after walking backwards or running.
  int frame(Facing facing, {double progress = 1, bool running = false, bool alternate = false}) {
    final int base = framesPerDirection * row(facing);
    if (progress >= 1 || progress <= 0) {
      return base;
    }
    final foot = progress >= stepStart && progress < stepEnd ? (alternate ? 1 : 3) : 0;
    return base + (running ? framesPerDirection * directionOrder.length : 0) + foot;
  }

  /// Two-frame cycle for small creatures: neutral, then a hop.
  int hopFrame(Facing facing, double progress, {double start = .18, double end = .78}) => row(facing) * 2 + (progress >= start && progress < end ? 1 : 0);
}

/// The direction of travel from [from] to [to], or [fallback] in place.
Facing heading(Cell from, Cell to, Facing fallback) {
  final Point<int> delta = to - from;
  if (delta.x != 0) {
    return delta.x > 0 ? Facing.right : Facing.left;
  }
  if (delta.y != 0) {
    return delta.y > 0 ? Facing.down : Facing.up;
  }
  return fallback;
}

/// A wing-beat sequence for flying creatures, at about 9.5 frames per second.
int flapFrame(double time, {List<int> beat = const [0, 0, 1, 2, 3, 3, 4, 5, 1]}) => beat[(time * 9.5).floor() % beat.length];

/// Advances a walk by [seconds], returning the time left after reaching
/// the next cell. Check arrivals and collisions before spending that time
/// on another step. A blocked move or a change of scene ends the walk.
({double progress, double remaining}) advanceStep(double progress, double duration, double seconds) {
  if (duration <= 0 || !duration.isFinite || progress < 0 || progress > 1 || !progress.isFinite || seconds < 0 || !seconds.isFinite) {
    throw ArgumentError('Expected positive duration, progress in [0, 1] and non-negative elapsed time');
  }
  final double left = (1 - progress) * duration;
  if (seconds >= left) {
    return (progress: 1.0, remaining: seconds - left);
  }
  return (progress: min(1.0, progress + seconds / duration), remaining: 0.0);
}
