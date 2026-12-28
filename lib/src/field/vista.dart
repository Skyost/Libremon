import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/field/connections.dart';
import 'package:libremon/src/field/facing.dart';

/// A neighbouring map, with its projected bounds.
class Vista<K extends Object> extends VistaPlacement<K> {
  /// Use an indexed placement from [MapLinks.placements].
  Vista.from(super.other) : super.from();

  /// Its area in map pixels of the current map, for cells of [tile] pixels.
  Rect bounds(Size tile) => Rect.fromLTWH(origin.x * tile.width, origin.y * tile.height, size.$1 * tile.width, size.$2 * tile.height);
}

/// The maps visible beyond the edges of the current one, so the world looks
/// continuous across seams, and a camera that eases across them.
///
/// Seams that open onto the same neighbour at the same offset share one
/// vista, with several openings.
class MapVistas<K extends Object> {
  /// The vistas of [here] from the seams of [links].
  MapVistas(this.here, this.links, {this.tileSize = const Size.square(32)}) {
    vistas = List.unmodifiable(links.placements(here).map(Vista<K>.from));
  }

  /// The current map.
  final K here;

  /// The seams between maps.
  final MapLinks<K> links;

  /// The size of a cell, in map pixels.
  final Size tileSize;

  /// The neighbours of [here].
  late final List<Vista<K>> vistas;

  (int, int) get _size => links.sizes[here]!;

  /// The vistas that intersect [view], in map pixels of the current map,
  /// enlarged by [margin] so tall scenery near the border is not cut.
  Iterable<Vista<K>> visible(Rect view, {double margin = 0}) => vistas.where((v) => v.bounds(tileSize).overlaps(view.inflate(margin)));

  /// Paints each visible neighbour with [paint], which receives the
  /// neighbour and its offset in map pixels. Translate by the offset and
  /// draw the neighbour as usual, with its residents at home.
  void paint(Canvas canvas, Rect view, void Function(Canvas canvas, K map, Offset offset) paint, {double margin = 0}) {
    for (final Vista<K> v in visible(view, margin: margin)) {
      final Offset offset = v.bounds(tileSize).topLeft;
      canvas
        ..save()
        ..translate(offset.dx, offset.dy);
      paint(canvas, v.map, offset);
      canvas.restore();
    }
  }

  /// The maps to keep and warm for [view], in map pixels of the current
  /// map: `visible` holds [here] and every neighbour in view, to pin in a
  /// cache, and `ahead` the neighbours within [reach] cells, nearest first
  /// to a point [lead] cells in front of the view in direction [facing].
  ({Set<K> visible, List<K> ahead}) preloadOrder(Rect view, {Facing? facing, double reach = 8, double lead = 4}) {
    final visible = <K>{here};
    final candidates = <(K, double)>[];
    final Rect nearby = view.inflate(reach * tileSize.width);
    final Offset ahead = facing == null ? view.center : view.center.translate(facing.x * lead * tileSize.width, facing.y * lead * tileSize.height);
    for (final Vista<K> v in vistas) {
      final Rect r = v.bounds(tileSize);
      if (r.overlaps(view)) {
        visible.add(v.map);
      } else if (r.overlaps(nearby)) {
        final double x = ahead.dx - ahead.dx.clamp(r.left, r.right);
        final double y = ahead.dy - ahead.dy.clamp(r.top, r.bottom);
        candidates.add((v.map, x * x + y * y));
      }
    }
    candidates.sort((a, b) => a.$2.compareTo(b.$2));
    final order = <K>[
      for (final (K map, _) in candidates)
        if (!visible.contains(map)) map,
    ];
    return (visible: visible, ahead: order.toSet().toList());
  }

  /// The camera focus, in map pixels, once eased across the seams.
  ///
  /// [clamped] is the focus clamped to the current map, [target] what it
  /// follows, such as the player, and [view] the visible size in map
  /// pixels. Near an opening the camera stops clamping, so the next map
  /// comes into view before the crossing, and along the border it stays
  /// within the part both maps share. [reach] is in cells.
  Offset follow(Offset clamped, Offset target, Size view, {double reach = 6}) {
    final (int w, int h) = _size;
    final double tw = tileSize.width;
    final double th = tileSize.height;
    var focus = clamped;
    double shared(double p, int span, int offset, int next, double margin, double cell) {
      final double start = max(0, offset) * cell;
      final double end = min(span, offset + next) * cell;
      final num pad = margin.clamp(0.0, max(0.0, (end - start) / 2));
      return start + pad > end - pad ? (start + end) / 2 : p.clamp(start + pad, end - pad);
    }

    for (final Vista<K> v in vistas) {
      final horizontal = v.side.x != 0;
      final double k = v.cameraWeight(horizontal ? target.dy / th : target.dx / tw);
      if (k == 0) {
        continue;
      }
      final double distance = switch (v.side) {
        Facing.left => target.dx / tw,
        Facing.right => w - target.dx / tw,
        Facing.up => target.dy / th,
        Facing.down => h - target.dy / th,
      };
      final double t = ((reach - distance) / (reach - 1)).clamp(0.0, 1.0);
      final double align = t * t * (3 - 2 * t);
      if (horizontal) {
        final double y = shared(target.dy, h, v.origin.y, v.size.$2, view.height / 2 - 3 * th, th);
        final double x = (target.dx - clamped.dx) * v.side.x > 0 ? target.dx : focus.dx;
        focus = Offset.lerp(focus, Offset(x, focus.dy + (y - focus.dy) * align), k)!;
      } else {
        final double x = shared(target.dx, w, v.origin.x, v.size.$1, view.width / 2 - 4 * tw, tw);
        final double y = (target.dy - clamped.dy) * v.side.y > 0 ? target.dy : focus.dy;
        focus = Offset.lerp(focus, Offset(focus.dx + (x - focus.dx) * align, y), k)!;
      }
    }
    return focus;
  }
}
