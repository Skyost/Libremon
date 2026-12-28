import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'package:libremon/src/field/collision.dart';
import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/field_map.dart';

/// One draw call with optional anchor for depth diagnostics.
typedef InspectorHit = ({String name, Rect bounds, double depth, int level, double? anchorX});

/// The layers of the inspector.
enum InspectorLayer {
  /// Blocked, occupied, water and ice cells.
  collision,

  /// Elevation numbers and one-way links.
  levels,

  /// The bounds and names of everything recorded this frame.
  objects,

  /// Grid lines and cell coordinates.
  grid,
}

/// A debug overlay for the field. Toggle layers with F1 to F4, record what
/// you draw with [record], then [draw] the overlay last. Hover or click a
/// point and call [inspect] to list what is drawn there, topmost first.
/// Coordinates are logical screen pixels.
class FieldInspector {
  /// The layers shown.
  final active = <InspectorLayer>{};
  final _hits = <InspectorHit>[];

  /// Current frame in draw order.
  Iterable<InspectorHit> get hits => _hits;

  /// Hits at a point, frontmost first.
  Iterable<InspectorHit> hitsAt(Offset p) => _hits.reversed.where((h) => h.bounds.contains(p));

  /// Whether any layer is shown.
  bool get visible => active.isNotEmpty;

  /// Toggles a layer with F1 to F4. Returns true when the key was used.
  bool handle(KeyEvent event) {
    if (event is! KeyDownEvent) {
      return false;
    }
    final List<LogicalKeyboardKey> keys = [
      LogicalKeyboardKey.f1,
      LogicalKeyboardKey.f2,
      LogicalKeyboardKey.f3,
      LogicalKeyboardKey.f4,
    ];
    final int i = keys.indexOf(event.logicalKey);
    if (i < 0) {
      return false;
    }
    final InspectorLayer layer = InspectorLayer.values[i];
    if (!active.remove(layer)) {
      active.add(layer);
    }
    return true;
  }

  /// Clears the records. Call it at the start of each frame.
  void begin() => _hits.clear();

  /// Records an object drawn at [bounds], in drawing order.
  void record(String name, Rect bounds, {double depth = 0, int level = 0, double? anchorX}) {
    if (visible) {
      _hits.add((name: name, bounds: bounds, depth: depth, level: level, anchorX: anchorX));
    }
  }

  /// Names drawn at [p], topmost first.
  Iterable<String> inspect(Offset p) => hitsAt(p).map((h) => '${h.name}  depth ${h.depth.toStringAsFixed(1)}  level ${h.level}');

  /// Draws the overlay. [origin] is the screen position of the map's top
  /// left corner and [cellSize] the screen size of one cell.
  void draw(
    Canvas canvas,
    FieldCollision collision, {
    required Offset origin,
    required double cellSize,
    Size? view,
  }) {
    if (!visible) {
      return;
    }
    final FieldMap map = collision.map;
    Rect cell(Cell p) => Rect.fromLTWH(origin.dx + p.x * cellSize, origin.dy + p.y * cellSize, cellSize, cellSize);
    final Rect? screen = view == null ? null : Offset.zero & view;
    void label(String text, Offset at, Color color, [double size = 10]) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: color,
            fontSize: size,
            shadows: const [Shadow(blurRadius: 2, color: Color(0xff000000))],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      painter.paint(canvas, at);
      painter.dispose();
    }

    for (var y = 0; y < map.height; y++) {
      for (var x = 0; x < map.width; x++) {
        final Point<int> p = Cell(x, y);
        final Rect r = cell(p);
        if (screen != null && !screen.overlaps(r)) {
          continue;
        }
        if (active.contains(InspectorLayer.collision)) {
          final Color? color = switch (map.at(p)) {
            _ when collision.blocked(p) && map.walkable(p) => const Color(0x66ff8a00),
            Surface.wall || Surface.pit => const Color(0x55ff2a2a),
            Surface.water => const Color(0x553aa0ff),
            Surface.ice => const Color(0x5582f0ff),
            _ when collision.occupiedAt(p) => const Color(0x66ffe000),
            _ => null,
          };
          if (color != null) {
            canvas.drawRect(r, Paint()..color = color);
          }
        }
        if (active.contains(InspectorLayer.grid)) {
          canvas.drawRect(
            r,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = const Color(0x40ffffff),
          );
          if (x % 4 == 0 && y % 4 == 0) {
            label('$x,$y', r.topLeft + const Offset(2, 1), const Color(0xffffffff), 8);
          }
        }
        if (active.contains(InspectorLayer.levels)) {
          final int level = map.grid.level(p);
          if (level != 0) {
            label('$level', r.topLeft + const Offset(3, 2), const Color(0xff7dffb0));
          }
        }
      }
    }
    if (active.contains(InspectorLayer.levels)) {
      final pen = Paint()
        ..color = const Color(0xff7dffb0)
        ..strokeWidth = 2;
      for (final (a, b) in map.grid.links) {
        canvas.drawLine(cell(a).center, Offset.lerp(cell(a).center, cell(b).center, .8)!, pen);
      }
    }
    if (active.contains(InspectorLayer.objects)) {
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xffff4fd8);
      for (final InspectorHit hit in _hits) {
        canvas.drawRect(hit.bounds, pen);
        label(hit.name, hit.bounds.topLeft, const Color(0xffff9ff0), 9);
      }
    }
    label(
      [
        for (final (i, layer) in InspectorLayer.values.indexed) '${active.contains(layer) ? '■' : '□'} F${i + 1} ${layer.name}',
      ].join('   '),
      const Offset(12, 12),
      const Color(0xff7ff6ff),
      12,
    );
  }
}
