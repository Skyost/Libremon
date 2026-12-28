import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// Paints a pixel-art window from a sheet of 3 × 3 tiles of [tile] pixels:
/// corners, edges and centre. Edges are repeated rather than stretched so
/// their motifs stay intact. Several frames can be stacked vertically in
/// the sheet, for an animated border.
class FramePainter extends CustomPainter {
  /// Paints frame number [frame] of [sheet].
  FramePainter(this.sheet, {this.tile = 8, this.frame = 0, this.scale = 2, this.fill});

  /// The sheet of frames.
  final ui.Image sheet;

  /// The size of a tile of the sheet.
  final int tile;

  /// Which frame of the sheet to use.
  final int frame;

  /// Screen pixels per sheet pixel.
  final double scale;

  /// Paints the centre with a flat colour instead of the centre tile.
  final Color? fill;

  @override
  void paint(Canvas canvas, Size size) {
    final double px = min(scale, min(size.width, size.height) / (3 * tile));
    final double step = tile * px;
    if (step <= 0) {
      return;
    }
    final ink = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;
    void piece(int col, int row, double x, double y, double w, double h) => canvas.drawImageRect(
      sheet,
      Rect.fromLTWH(tile * col * 1.0, tile * (3 * frame + row) * 1.0, w / px, h / px),
      Rect.fromLTWH(x, y, w, h),
      ink,
    );
    final double right = size.width - step;
    final double bottom = size.height - step;
    if (fill case final color?) {
      canvas.drawRect(Rect.fromLTRB(step, step, right, bottom), Paint()..color = color);
    }
    void strip(int row, double y, double h) {
      piece(0, row, 0, y, step, h);
      piece(2, row, right, y, step, h);
      if (row == 1 && fill != null) {
        return;
      }
      for (var x = step; x < right; x += step) {
        piece(1, row, x, y, min(right - x, step), h);
      }
    }

    strip(0, 0, step);
    for (var y = step; y < bottom; y += step) {
      strip(1, y, min(bottom - y, step));
    }
    strip(2, bottom, step);
  }

  @override
  bool shouldRepaint(FramePainter old) => old.sheet != sheet || old.frame != frame || old.scale != scale || old.fill != fill;
}
