import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon_example/world.dart';

/// Draws a [World] with plain shapes. Replace them with your own art.
class WorldPainter extends CustomPainter {
  /// Repaints whenever [world] changes.
  WorldPainter(this.world) : super(repaint: world);

  /// The world to draw.
  final World world;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..drawColor(const Color(0xff24543a), BlendMode.src);
    world.camera.pose.applyTo(canvas, size);
    for (var y = 0; y < world.map.height; y++) {
      for (var x = 0; x < world.map.width; x++) {
        _paintCell(canvas, Cell(x, y));
      }
    }
    // The lowest character on screen is drawn last, in front of the other.
    final characters = <(Point<num>, Facing, Color)>[
      (world.guide, Facing.down, const Color(0xff7a4fb5)),
      (world.heroPosition, world.facing, const Color(0xffd9483b)),
    ]..sort((a, b) => a.$1.y.compareTo(b.$1.y));
    for (final (Point<num> position, Facing facing, Color color) in characters) {
      _paintCharacter(canvas, position, facing, color);
    }
  }

  void _paintCell(Canvas canvas, Cell cell) {
    final rect = Rect.fromLTWH(cell.x * tile, cell.y * tile, tile, tile);
    final Surface surface = world.map.at(cell);
    final Color ground = surface == Surface.water ? const Color(0xff4a9fd8) : const Color(0xff7cc36a);
    // Slightly larger than the cell, so no gap shows between two of them.
    canvas.drawRect(rect.inflate(.5), Paint()..color = ground);
    // The same cell always gets the same detail.
    final int detail = cellHash(cell.x, cell.y);
    switch (surface) {
      case Surface.wall:
        canvas
          ..drawCircle(rect.center + const Offset(0, 3), 15, Paint()..color = const Color(0xff24543a))
          ..drawCircle(rect.center - const Offset(2, 2), 12, Paint()..color = const Color(0xff357a4b));
      case Surface.water:
        canvas.drawLine(
          rect.topLeft + Offset(6, 8 + detail % 16),
          rect.topLeft + Offset(16, 8 + detail % 16),
          Paint()
            ..color = const Color(0xff9ed3f2)
            ..strokeWidth = 2,
        );
      case _:
        if (detail % 5 == 0) {
          canvas.drawCircle(rect.topLeft + Offset(8 + detail % 16, 10 + detail % 13), 2.5, Paint()..color = const Color(0xfffff3b0));
        }
    }
  }

  void _paintCharacter(Canvas canvas, Point<num> position, Facing facing, Color color) {
    final Offset feet = Offset(position.x + .5, position.y + .9) * tile;
    final Offset head = feet - const Offset(0, 22);
    final look = Offset(facing.x * 4, facing.y * 2);
    canvas
      ..drawOval(Rect.fromCenter(center: feet, width: 20, height: 7), Paint()..color = const Color(0x40000000))
      ..drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(feet.dx - 8, feet.dy - 17, feet.dx + 8, feet.dy), const Radius.circular(5)),
        Paint()..color = color,
      )
      ..drawCircle(head, 8, Paint()..color = const Color(0xfff2c9a0));
    if (facing != Facing.up) {
      final eyes = Paint()..color = const Color(0xff2b3440);
      canvas
        ..drawCircle(head + look + const Offset(-2.5, 0), 1.3, eyes)
        ..drawCircle(head + look + const Offset(2.5, 0), 1.3, eyes);
    }
  }

  @override
  bool shouldRepaint(WorldPainter oldDelegate) => oldDelegate.world != world;
}
