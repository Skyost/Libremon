import 'dart:ui';

import 'package:libremon/src/field/layers.dart';
import 'package:libremon/src/rendering/frame_view.dart';
import 'package:libremon/src/rendering/light.dart';

/// Writable outputs are scoped to the current frame. Scenery and actors
/// submit to one depth queue, even when collected by separate passes.
final class FrameContext {
  /// [lights] can be the list consumed by the lighting post-process.
  FrameContext(this.view, this.canvas, this.lights);

  /// Frozen camera and solar inputs.
  final FrameView view;

  /// Drawing target in logical pixels.
  final Canvas canvas;

  /// Point lights emitted by this frame.
  final List<Light> lights;

  /// Commands waiting for depth composition.
  final layers = FieldLayers();
}

/// A named operation with the same input type as the rest of its sequence.
typedef RenderStep<K, T> = (K, void Function(FrameContext, T));

/// An ordered group of named drawing operations. The game supplies the
/// keys and draws in submission order, including for adjacent map views.
final class RenderPipeline<K extends Object> {
  /// Passes temporarily omitted for diagnostics.
  final disabled = <K>{};

  /// Optional CPU timing. Nested submissions are included in their parent.
  /// A pass may run several times when multiple maps are visible.
  void Function(K key, Duration elapsed)? onTiming;

  /// Executes a reusable sequence, preserving submission and depth order.
  void execute<T>(FrameContext frame, T input, Iterable<RenderStep<K, T>> steps) {
    for (final (key, paint) in steps) {
      run(key, frame, input, paint);
    }
  }

  /// Runs one pass with only its frame and typed input. Timing includes
  /// command collection. Deferred drawing is measured at depth composition.
  void run<T>(K key, FrameContext frame, T input, void Function(FrameContext, T) paint) {
    if (disabled.contains(key)) {
      return;
    }
    final void Function(K, Duration)? observer = onTiming;
    if (observer == null) {
      paint(frame, input);
      return;
    }
    final watch = Stopwatch()..start();
    try {
      paint(frame, input);
    } finally {
      watch.stop();
      observer(key, watch.elapsed);
    }
  }
}
