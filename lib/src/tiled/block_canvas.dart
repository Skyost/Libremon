import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:libremon/src/tiled/tile_work.dart' show rasterizeBlocks, tileWindow;

/// A canvas that records a large map as one picture per square block.
///
/// Draw on it as on any canvas, in map pixels: each operation goes to the
/// blocks its bounds touch. Rasterising a block then replays only its own
/// operations instead of the whole map, which makes moving a texture
/// window around a large map about three times cheaper per block. Save,
/// transform and clip calls reach a block only when something is drawn in
/// it.
///
/// Operations without known bounds, such as pictures, vertices, atlases,
/// shadows and paints with a mask or image filter, go to every block inside
/// the current clip. A layer only exists in the blocks something is drawn
/// in, so a layer paint that would colour transparent pixels does not.
class BlockCanvas implements Canvas {
  /// Records a map of [size] map pixels in blocks of [block] pixels.
  BlockCanvas(this.size, {this.block = 512}) : columns = max(1, (size.width / block).ceil()), rows = max(1, (size.height / block).ceil()) {
    if (block <= 0) {
      throw ArgumentError.value(block, 'block');
    }
    for (var i = 0; i < columns * rows; i++) {
      final recorder = PictureRecorder();
      _recorders.add(recorder);
      _canvases.add(
        Canvas(recorder)..translate(-(i % columns) * block.toDouble(), -(i ~/ columns) * block.toDouble()),
      );
      _applied.add([0]);
    }
    _used = List.filled(columns * rows, false);
  }

  /// The size of the map, in map pixels.
  final Size size;

  /// The side of a block, in map pixels.
  final int block;

  /// Blocks across.
  final int columns;

  /// Blocks down.
  final int rows;

  final _recorders = <PictureRecorder>[];
  final _canvases = <Canvas>[];
  late final List<bool> _used;

  // The state stack. Each level has the operations to replay in a block,
  // the call that opened it and the blocks where it is open. _applied[i]
  // has, for each open level of block i, how many operations it replayed.
  final _levels = <_Level>[_Level(null, _Affine.identity, Rect.largest)];
  final _applied = <List<int>>[];

  _Level get _top => _levels.last;

  /// Whether the blocks are still being recorded.
  bool get isRecording => _recorders.first.isRecording;

  /// Ends the recording. The caller owns the blocks.
  TileBlocks finish() {
    if (!isRecording) {
      throw StateError('The recording has been closed');
    }
    final pictures = <Picture?>[];
    for (var i = 0; i < _recorders.length; i++) {
      final Picture picture = _recorders[i].endRecording();
      if (_used[i]) {
        pictures.add(picture);
      } else {
        picture.dispose();
        pictures.add(null);
      }
    }
    return TileBlocks._(size, block, columns, rows, pictures);
  }

  /// Drops the recording.
  void cancel() {
    if (isRecording) {
      for (final PictureRecorder r in _recorders) {
        r.endRecording().dispose();
      }
    }
  }

  // Brings block [i] up to the current state.
  Canvas _sync(int i) {
    final Canvas canvas = _canvases[i];
    final List<int> applied = _applied[i];
    for (var level = 0; level < _levels.length; level++) {
      final _Level l = _levels[level];
      if (level >= applied.length) {
        l.open(canvas);
        l.blocks.add(i);
        applied.add(0);
      }
      for (int k = applied[level]; k < l.ops.length; k++) {
        l.ops[k](canvas);
      }
      applied[level] = l.ops.length;
    }
    _used[i] = true;
    return canvas;
  }

  void _state(void Function(Canvas canvas) op) => _top.ops.add(op);

  // Draws in every block that [local], in current coordinates, touches.
  void _draw(Rect? local, Paint? paint, void Function(Canvas canvas) op, {double pad = 1}) {
    Rect area = _top.clip.intersect(Offset.zero & size);
    if (local != null && paint?.maskFilter == null && paint?.imageFilter == null && !_top.matrix.general) {
      var grow = pad;
      if (paint != null && paint.style == PaintingStyle.stroke) {
        grow += max(1.0, paint.strokeWidth) * max(1.0, paint.strokeJoin == StrokeJoin.miter ? paint.strokeMiterLimit : 1);
      }
      area = area.intersect(_top.matrix.bounds(local.inflate(grow)));
    }
    if (area.width <= 0 || area.height <= 0) {
      return;
    }
    final int x0 = max(0, (area.left / block).floor());
    final int y0 = max(0, (area.top / block).floor());
    final int x1 = min(columns - 1, ((area.right - 1e-6) / block).floor());
    final int y1 = min(rows - 1, ((area.bottom - 1e-6) / block).floor());
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        op(_sync(y * columns + x));
      }
    }
  }

  void _clip(Rect local, ClipOp op, void Function(Canvas canvas) apply) {
    _state(apply);
    if (op == ClipOp.intersect) {
      final _Level l = _top;
      l.clip = l.matrix.general ? l.clip : l.clip.intersect(l.matrix.bounds(local));
    }
  }

  void _matrix(_Affine next, void Function(Canvas canvas) apply) {
    _state(apply);
    _top.matrix = next;
  }

  @override
  void save() {
    final _Level l = _top;
    _levels.add(_Level((c) => c.save(), l.matrix, l.clip));
  }

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    final _Level l = _top;
    // A copy, since the caller may change the paint afterwards.
    final layer = Paint()
      ..color = paint.color
      ..blendMode = paint.blendMode
      ..colorFilter = paint.colorFilter
      ..imageFilter = paint.imageFilter
      ..filterQuality = paint.filterQuality
      ..isAntiAlias = paint.isAntiAlias
      ..invertColors = paint.invertColors;
    _levels.add(_Level((c) => c.saveLayer(bounds, layer), l.matrix, bounds == null || l.matrix.general ? l.clip : l.clip.intersect(l.matrix.bounds(bounds))));
  }

  @override
  void restore() {
    if (_levels.length == 1) {
      return;
    }
    final _Level l = _levels.removeLast();
    for (final int i in l.blocks) {
      _canvases[i].restore();
      _applied[i].removeLast();
    }
  }

  @override
  void restoreToCount(int count) {
    while (_levels.length > max(1, count)) {
      restore();
    }
  }

  @override
  int getSaveCount() => _levels.length;

  @override
  void translate(double dx, double dy) => _matrix(_top.matrix.translate(dx, dy), (c) => c.translate(dx, dy));

  @override
  void scale(double sx, [double? sy]) => _matrix(_top.matrix.scale(sx, sy ?? sx), (c) => c.scale(sx, sy));

  @override
  void rotate(double radians) => _matrix(_top.matrix.rotate(radians), (c) => c.rotate(radians));

  @override
  void skew(double sx, double sy) => _matrix(_top.matrix.skew(sx, sy), (c) => c.skew(sx, sy));

  @override
  void transform(Float64List matrix4) {
    final copy = Float64List.fromList(matrix4);
    _matrix(_top.matrix.multiply(_Affine.fromMatrix4(copy)), (c) => c.transform(copy));
  }

  @override
  Float64List getTransform() => _top.matrix.toMatrix4();

  @override
  void clipRect(Rect rect, {ClipOp clipOp = ClipOp.intersect, bool doAntiAlias = true}) => _clip(rect, clipOp, (c) => c.clipRect(rect, clipOp: clipOp, doAntiAlias: doAntiAlias));

  @override
  void clipRRect(RRect rrect, {bool doAntiAlias = true}) => _clip(rrect.outerRect, ClipOp.intersect, (c) => c.clipRRect(rrect, doAntiAlias: doAntiAlias));

  @override
  void clipRSuperellipse(RSuperellipse rsuperellipse, {bool doAntiAlias = true}) =>
      _clip(rsuperellipse.outerRect, ClipOp.intersect, (c) => c.clipRSuperellipse(rsuperellipse, doAntiAlias: doAntiAlias));

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) {
    final copy = Path.from(path);
    _clip(copy.getBounds(), ClipOp.intersect, (c) => c.clipPath(copy, doAntiAlias: doAntiAlias));
  }

  @override
  Rect getDestinationClipBounds() => _top.clip.intersect(Offset.zero & size);

  @override
  Rect getLocalClipBounds() => _top.matrix.inverseBounds(getDestinationClipBounds());

  @override
  void drawColor(Color color, BlendMode blendMode) => _draw(null, null, (c) => c.drawColor(color, blendMode));

  @override
  void drawPaint(Paint paint) => _draw(null, paint, (c) => c.drawPaint(paint));

  @override
  void drawLine(Offset p1, Offset p2, Paint paint) => _draw(Rect.fromPoints(p1, p2), _stroked(paint), (c) => c.drawLine(p1, p2, paint));

  @override
  void drawRect(Rect rect, Paint paint) => _draw(rect, paint, (c) => c.drawRect(rect, paint));

  @override
  void drawRRect(RRect rrect, Paint paint) => _draw(rrect.outerRect, paint, (c) => c.drawRRect(rrect, paint));

  @override
  void drawDRRect(RRect outer, RRect inner, Paint paint) => _draw(outer.outerRect, paint, (c) => c.drawDRRect(outer, inner, paint));

  @override
  void drawRSuperellipse(RSuperellipse rsuperellipse, Paint paint) => _draw(rsuperellipse.outerRect, paint, (c) => c.drawRSuperellipse(rsuperellipse, paint));

  @override
  void drawOval(Rect rect, Paint paint) => _draw(rect, paint, (c) => c.drawOval(rect, paint));

  @override
  void drawCircle(Offset c, double radius, Paint paint) => _draw(Rect.fromCircle(center: c, radius: radius), paint, (canvas) => canvas.drawCircle(c, radius, paint));

  @override
  void drawArc(Rect rect, double startAngle, double sweepAngle, bool useCenter, Paint paint) => _draw(rect, paint, (c) => c.drawArc(rect, startAngle, sweepAngle, useCenter, paint));

  @override
  void drawPath(Path path, Paint paint) {
    final copy = Path.from(path);
    _draw(copy.getBounds(), paint, (c) => c.drawPath(copy, paint));
  }

  @override
  void drawImage(Image image, Offset offset, Paint paint) => _draw(offset & Size(image.width.toDouble(), image.height.toDouble()), _filled(paint), (c) => c.drawImage(image, offset, paint));

  @override
  void drawImageRect(Image image, Rect src, Rect dst, Paint paint) => _draw(dst, _filled(paint), (c) => c.drawImageRect(image, src, dst, paint));

  @override
  void drawImageNine(Image image, Rect center, Rect dst, Paint paint) => _draw(dst, _filled(paint), (c) => c.drawImageNine(image, center, dst, paint));

  @override
  void drawPicture(Picture picture) => _draw(null, null, (c) => c.drawPicture(picture));

  @override
  void drawParagraph(Paragraph paragraph, Offset offset) =>
      _draw(offset & Size(max(paragraph.width, paragraph.longestLine), paragraph.height), null, (c) => c.drawParagraph(paragraph, offset), pad: 8);

  @override
  void drawPoints(PointMode pointMode, List<Offset> points, Paint paint) {
    if (points.isEmpty) {
      return;
    }
    final copy = List<Offset>.of(points);
    _draw(_pointBounds(copy), _stroked(paint), (c) => c.drawPoints(pointMode, copy, paint));
  }

  @override
  void drawRawPoints(PointMode pointMode, Float32List points, Paint paint) {
    if (points.length < 2) {
      return;
    }
    final copy = Float32List.fromList(points);
    _draw(_pointBounds([for (var i = 0; i + 1 < copy.length; i += 2) Offset(copy[i], copy[i + 1])]), _stroked(paint), (c) => c.drawRawPoints(pointMode, copy, paint));
  }

  @override
  void drawVertices(Vertices vertices, BlendMode blendMode, Paint paint) => _draw(null, null, (c) => c.drawVertices(vertices, blendMode, paint));

  @override
  void drawAtlas(Image atlas, List<RSTransform> transforms, List<Rect> rects, List<Color>? colors, BlendMode? blendMode, Rect? cullRect, Paint paint) =>
      _draw(cullRect, cullRect == null ? null : _filled(paint), (c) => c.drawAtlas(atlas, transforms, rects, colors, blendMode, cullRect, paint));

  @override
  void drawRawAtlas(Image atlas, Float32List rstTransforms, Float32List rects, Int32List? colors, BlendMode? blendMode, Rect? cullRect, Paint paint) =>
      _draw(cullRect, cullRect == null ? null : _filled(paint), (c) => c.drawRawAtlas(atlas, rstTransforms, rects, colors, blendMode, cullRect, paint));

  @override
  void drawShadow(Path path, Color color, double elevation, bool transparentOccluder) => _draw(null, null, (c) => c.drawShadow(path, color, elevation, transparentOccluder));

  static Rect _pointBounds(List<Offset> points) {
    double l = points.first.dx;
    double t = points.first.dy;
    double r = l;
    double b = t;
    for (final Offset p in points) {
      l = min(l, p.dx);
      t = min(t, p.dy);
      r = max(r, p.dx);
      b = max(b, p.dy);
    }
    return Rect.fromLTRB(l, t, r, b);
  }

  // Lines and points use the stroke width whatever the paint style.
  static Paint _stroked(Paint paint) => paint.style == PaintingStyle.stroke
      ? paint
      : (Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = paint.strokeWidth
          ..strokeJoin = StrokeJoin.round
          ..maskFilter = paint.maskFilter
          ..imageFilter = paint.imageFilter);

  // Images fill their destination whatever the paint style.
  static Paint _filled(Paint paint) => paint.style == PaintingStyle.fill
      ? paint
      : (Paint()
          ..maskFilter = paint.maskFilter
          ..imageFilter = paint.imageFilter);
}

/// A map recorded in blocks by [BlockCanvas].
class TileBlocks {
  TileBlocks._(this.size, this.block, this.columns, this.rows, this._pictures);

  /// The size of the map, in map pixels.
  final Size size;

  /// The side of a block, in map pixels.
  final int block;

  /// Blocks across.
  final int columns;

  /// Blocks down.
  final int rows;

  final List<Picture?> _pictures;
  bool _disposed = false;

  /// The picture of the block at [column], [row], in its own coordinates,
  /// or null when nothing was drawn there.
  Picture? picture(int column, int row) => _pictures[row * columns + column];

  /// The bounds of the block at [column], [row], in map pixels.
  Rect bounds(int column, int row) => Rect.fromLTWH(column * block.toDouble(), row * block.toDouble(), block.toDouble(), block.toDouble()).intersect(Offset.zero & size);

  /// Rasterises [region], in map pixels. Each block is drawn in its own
  /// coordinates, so the pixels do not change as the window moves, and a
  /// region aligned on blocks, as [tileWindow] chooses, matches
  /// [rasterizeBlocks] on a single recording exactly. With [previous], an earlier image and its
  /// region, the overlap is copied instead of drawn again; dispose it after
  /// the call.
  Image rasterize(Rect region, {(Image, Rect)? previous}) {
    if (_disposed) {
      throw StateError('The blocks have been disposed');
    }
    if (region.isEmpty) {
      throw ArgumentError.value(region, 'region');
    }
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    final ink = Paint()..isAntiAlias = false;
    final Rect retained = previous?.$2.intersect(region) ?? Rect.zero;
    if (!retained.isEmpty) {
      canvas.drawImageRect(previous!.$1, retained.shift(-previous.$2.topLeft), retained.shift(-region.topLeft), ink);
    }
    final int x0 = max(0, (region.left / block).floor());
    final int y0 = max(0, (region.top / block).floor());
    final int x1 = min(columns - 1, ((region.right - 1e-6) / block).floor());
    final int y1 = min(rows - 1, ((region.bottom - 1e-6) / block).floor());
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        final Picture? picture = this.picture(x, y);
        final Rect cell = bounds(x, y);
        final Rect tile = cell.intersect(region);
        if (picture == null || tile.isEmpty || (!retained.isEmpty && retained.intersect(tile) == tile)) {
          continue;
        }
        final crop = PictureRecorder();
        Canvas(crop)
          ..translate(cell.left - tile.left, cell.top - tile.top)
          ..drawPicture(picture);
        final Picture cropped = crop.endRecording();
        final Image image = cropped.toImageSync(tile.width.ceil(), tile.height.ceil());
        cropped.dispose();
        canvas.drawImage(image, tile.topLeft - region.topLeft, ink);
        image.dispose();
      }
    }
    final Picture result = recorder.endRecording();
    try {
      return result.toImageSync(region.width.ceil(), region.height.ceil());
    } finally {
      result.dispose();
    }
  }

  /// Releases the pictures.
  void dispose() {
    if (_disposed) {
      return;
    }
    _disposed = true;
    for (final Picture? p in _pictures) {
      p?.dispose();
    }
  }
}

class _Level {
  _Level(this.opener, this.matrix, this.clip);

  // The call that opened this level in a block, null for the root.
  final void Function(Canvas canvas)? opener;
  final ops = <void Function(Canvas canvas)>[];
  final blocks = <int>[];
  _Affine matrix;
  Rect clip;

  void open(Canvas canvas) => opener?.call(canvas);
}

// A 2D affine transform: (x, y) -> (a x + c y + e, b x + d y + f). [general]
// marks a perspective transform, whose bounds are not tracked.
class _Affine {
  const _Affine(this.a, this.b, this.c, this.d, this.e, this.f, {this.general = false});

  factory _Affine.fromMatrix4(Float64List m) {
    final bool general = m[2] != 0 || m[3] != 0 || m[6] != 0 || m[7] != 0 || m[8] != 0 || m[9] != 0 || m[10] != 1 || m[11] != 0 || m[14] != 0 || m[15] != 1;
    return _Affine(m[0], m[1], m[4], m[5], m[12], m[13], general: general);
  }

  static const identity = _Affine(1, 0, 0, 1, 0, 0);

  final double a;
  final double b;
  final double c;
  final double d;
  final double e;
  final double f;
  final bool general;

  _Affine multiply(_Affine o) => _Affine(
    a * o.a + c * o.b,
    b * o.a + d * o.b,
    a * o.c + c * o.d,
    b * o.c + d * o.d,
    a * o.e + c * o.f + e,
    b * o.e + d * o.f + f,
    general: general || o.general,
  );

  _Affine translate(double dx, double dy) => multiply(_Affine(1, 0, 0, 1, dx, dy));

  _Affine scale(double sx, double sy) => multiply(_Affine(sx, 0, 0, sy, 0, 0));

  _Affine rotate(double r) => multiply(_Affine(cos(r), sin(r), -sin(r), cos(r), 0, 0));

  _Affine skew(double sx, double sy) => multiply(_Affine(1, sy, sx, 1, 0, 0));

  Rect bounds(Rect r) {
    if (b == 0 && c == 0) {
      return Rect.fromPoints(Offset(a * r.left + e, d * r.top + f), Offset(a * r.right + e, d * r.bottom + f));
    }
    final List<Offset> corners = [
      for (final Offset p in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) Offset(a * p.dx + c * p.dy + e, b * p.dx + d * p.dy + f),
    ];
    return BlockCanvas._pointBounds(corners);
  }

  Rect inverseBounds(Rect r) {
    final double det = a * d - b * c;
    if (det == 0 || general) {
      return Rect.largest;
    }
    return _Affine(d / det, -b / det, -c / det, a / det, (c * f - d * e) / det, (b * e - a * f) / det).bounds(r);
  }

  Float64List toMatrix4() => Float64List.fromList([a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, f, 0, 1]);
}
