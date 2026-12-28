import 'dart:ui';

import 'package:flutter/scheduler.dart';

/// Work split into small steps and spread over frames within a time
/// budget, such as baking a large map without a hitch.
///
/// Write the work as a generator that yields between steps:
///
/// ```dart
/// Iterable<void> bake() sync* {
///   for (final region in cellRegions(map.width, map.height)) {
///     relief.paint(canvas, palette, region: region);
///     yield null;
///   }
/// }
/// await FrameSlices(bake()).run();
/// ```
class FrameSlices {
  /// Slices of [steps].
  FrameSlices(Iterable<void> steps) : _steps = steps.iterator;

  final Iterator<void> _steps;
  bool _done = false;

  /// Whether every step has run.
  bool get done => _done;

  /// Runs steps until [budget] has elapsed, or all of them without one.
  /// The budget is checked after each step, so at least one step runs.
  /// Returns true once every step has run.
  bool advance({Duration? budget}) {
    if (_done) {
      return true;
    }
    final Stopwatch? timer = budget == null ? null : (Stopwatch()..start());
    while (_steps.moveNext()) {
      if (timer != null && timer.elapsed >= budget!) {
        return false;
      }
    }
    return _done = true;
  }

  /// Runs every step, at most [budget] per frame. Returns false if
  /// [cancelled] became true between two frames, true once done.
  Future<bool> run({Duration budget = const Duration(microseconds: 1500), bool Function()? cancelled}) async {
    while (!advance(budget: budget)) {
      await SchedulerBinding.instance.endOfFrame;
      if (cancelled?.call() ?? false) {
        return false;
      }
    }
    return true;
  }
}

/// Map pixels per pixel of a 32 pixel reference cell, for procedural art
/// drawn at that size.
extension CellScale on Size {
  /// The horizontal scale from a 32 pixel cell.
  double get unit => width / 32;

  /// Runs [paint] on [canvas] scaled so a 32 pixel cell fills one of this size.
  void paintIn(Canvas canvas, void Function() paint) {
    canvas
      ..save()
      ..scale(width / 32, height / 32);
    paint();
    canvas.restore();
  }
}
