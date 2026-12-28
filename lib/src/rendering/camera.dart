import 'dart:ui';

import 'package:libremon/src/camera/camera_rig.dart';

/// Project a single camera snapshot, including shake, in logical pixels.
extension CanvasCamera on CameraPose {
  /// Map a point in the world to its location on the viewport.
  Offset project(Offset point, Size viewport) => viewport.center(Offset.zero) + (point - Offset(center.x, center.y)) * zoom;

  /// Centre a canvas on this pose. The caller owns save and restore.
  void applyTo(Canvas canvas, Size viewport) {
    canvas
      ..translate(viewport.width / 2, viewport.height / 2)
      ..scale(zoom)
      ..translate(-center.x, -center.y);
  }
}
