import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/travel.dart';

/// Colours of an [AtlasView].
class AtlasStyle {
  /// An atlas palette.
  const AtlasStyle({
    this.road = const Color(0xffe8d9a8),
    this.roadWidth = .32,
    this.place = const Color(0xff4d6f9c),
    this.reachable = const Color(0xffd9a441),
    this.outline = const Color(0xff1f2a3d),
    this.cursor = const Color(0xffffffff),
    this.here = const Color(0xffe2574c),
  });

  /// Roads between places.
  final Color road;

  /// Road width, in grid units.
  final double roadWidth;

  /// A place one cannot travel to.
  final Color place;

  /// A place one can travel to.
  final Color reachable;

  /// The outline of places.
  final Color outline;

  /// The selection ring.
  final Color cursor;

  /// The player's position.
  final Color here;
}

/// A regional map drawn from a [RegionalAtlas]: roads, places, saved
/// markers, the player and the selection, which follows the arrow keys,
/// taps and clicks.
///
/// Places and roads are in grid units, the same as the atlas bounds; the
/// view scales the [columns] × [rows] grid to fit and centres it. Draw the
/// land itself in [background], which receives the same layout.
class AtlasView<T extends Object> extends StatelessWidget {
  /// A map of [atlas] with [selected] highlighted.
  const AtlasView({
    super.key,
    required this.atlas,
    required this.selected,
    required this.columns,
    required this.rows,
    required this.onSelect,
    this.onConfirm,
    this.here,
    this.roads = const [],
    this.marker,
    this.markerBuilder,
    this.background,
    this.style = const AtlasStyle(),
    this.focusNode,
    this.autofocus = true,
  });

  /// The places and travel rules.
  final RegionalAtlas<T> atlas;

  /// The selected place.
  final T selected;

  /// Where the player is, if on this map.
  final T? here;

  /// Width of the grid.
  final int columns;

  /// Height of the grid.
  final int rows;

  /// Roads as polylines, in grid units.
  final List<List<Point<double>>> roads;

  /// The saved marker of a place, such as `markers[place]`.
  final int? Function(T place)? marker;

  /// The widget for a marker symbol, centred on its place.
  final Widget Function(BuildContext context, int symbol)? markerBuilder;

  /// Paints the land under everything, with the size of one grid unit.
  final Widget Function(BuildContext context, double unit)? background;

  /// The colours.
  final AtlasStyle style;

  /// Called with a new selection.
  final ValueChanged<T> onSelect;

  /// Called with Enter, Space, or a tap on the selected place.
  final ValueChanged<T>? onConfirm;

  /// The focus node for the keyboard, if managed outside.
  final FocusNode? focusNode;

  /// Whether to take the focus when shown.
  final bool autofocus;

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final Facing? direction = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => Facing.up,
      LogicalKeyboardKey.arrowDown => Facing.down,
      LogicalKeyboardKey.arrowLeft => Facing.left,
      LogicalKeyboardKey.arrowRight => Facing.right,
      _ => null,
    };
    if (direction != null) {
      final T next = atlas.move(selected, direction);
      if (next != selected) {
        onSelect(next);
      }
      return KeyEventResult.handled;
    }
    if (event is KeyDownEvent && (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.space)) {
      onConfirm?.call(selected);
      return onConfirm == null ? KeyEventResult.ignored : KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focusNode,
    autofocus: autofocus,
    onKeyEvent: _key,
    child: LayoutBuilder(
      builder: (context, box) {
        final double unit = min(box.maxWidth / columns, box.maxHeight / rows);
        final Size size = Size(unit * columns, unit * rows);
        Widget at(Point<double> p, Widget child) => Positioned(
          left: p.x * unit - unit,
          top: p.y * unit - unit,
          width: unit * 2,
          height: unit * 2,
          child: Center(child: child),
        );
        return Center(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              final T? hit = atlas.pointAt(Point(details.localPosition.dx / unit, details.localPosition.dy / unit));
              if (hit == null) {
                return;
              }
              if (hit == selected) {
                onConfirm?.call(hit);
              } else {
                onSelect(hit);
              }
            },
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                children: [
                  if (background != null) Positioned.fill(child: background!(context, unit)),
                  Positioned.fill(
                    child: CustomPaint(painter: _AtlasPainter<T>(this, unit)),
                  ),
                  if (marker != null && markerBuilder != null)
                    for (final T place in atlas.spots)
                      if (marker!(place) case final int symbol) at(atlas.center(place), markerBuilder!(context, symbol)),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _AtlasPainter<T extends Object> extends CustomPainter {
  _AtlasPainter(this.view, this.unit);

  final AtlasView<T> view;
  final double unit;

  Rect _rect(T place) {
    final Rectangle<num> r = view.atlas.bounds(place);
    return Rect.fromLTWH(r.left * unit, r.top * unit, r.width * unit, r.height * unit);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final AtlasStyle s = view.style;
    final road = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s.roadWidth * unit
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = s.road;
    for (final List<Point<double>> line in view.roads) {
      if (line.length < 2) {
        continue;
      }
      canvas.drawPath(Path()..addPolygon([for (final Point<double> p in line) Offset(p.x * unit, p.y * unit)], false), road);
    }
    final fill = Paint();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = max(1, unit * .12)
      ..color = s.outline;
    for (final T place in view.atlas.spots) {
      final RRect r = RRect.fromRectAndRadius(_rect(place).deflate(unit * .08), Radius.circular(unit * .2));
      canvas
        ..drawRRect(r, fill..color = view.atlas.canTravel(place) ? s.reachable : s.place)
        ..drawRRect(r, edge);
    }
    final T? here = view.here;
    if (here != null && view.atlas.spots.contains(here)) {
      final Point<double> c = view.atlas.center(here);
      canvas
        ..drawCircle(Offset(c.x * unit, c.y * unit), unit * .42, fill..color = s.outline)
        ..drawCircle(Offset(c.x * unit, c.y * unit), unit * .32, fill..color = s.here);
    }
    final RRect ring = RRect.fromRectAndRadius(_rect(view.selected).inflate(unit * .18), Radius.circular(unit * .34));
    canvas
      ..drawRRect(
        ring,
        edge
          ..strokeWidth = max(2, unit * .28)
          ..color = s.outline,
      )
      ..drawRRect(
        ring,
        edge
          ..strokeWidth = max(1, unit * .14)
          ..color = s.cursor,
      );
  }

  @override
  bool shouldRepaint(_AtlasPainter<T> old) => old.view != view || old.unit != unit;
}
