import 'dart:typed_data';
import 'dart:ui';

/// Many small rectangles drawn in one call, for pixel-art detail such as
/// gravel, planks or foam.
///
/// Recording hundreds of separate rectangles costs more than drawing them:
/// a batch writes them to typed arrays and sends one mesh instead.
/// Rectangles are drawn in the order added, without anti-aliasing, and
/// later ones blend over earlier ones.
class RectBatch {
  /// An empty batch with room for [capacity] rectangles before it grows.
  RectBatch([int capacity = 256]) : _points = Float32List(capacity * 12), _colors = Int32List(capacity * 6);

  Float32List _points;
  Int32List _colors;
  int _count = 0;
  static final _paint = Paint()..isAntiAlias = false;

  /// The rectangles added since the last [draw] or [clear].
  int get length => _count;

  /// Whether nothing is waiting to be drawn.
  bool get isEmpty => _count == 0;

  /// Adds a rectangle of colour [argb], as `0xAARRGGBB`. Fully transparent
  /// and empty rectangles are skipped.
  void add(double left, double top, double width, double height, int argb) {
    if (width <= 0 || height <= 0 || argb >>> 24 == 0) {
      return;
    }
    if ((_count + 1) * 6 > _colors.length) {
      _grow();
    }
    final double right = left + width;
    final double bottom = top + height;
    final int p = _count * 12;
    _points
      ..[p] = left
      ..[p + 1] = top
      ..[p + 2] = right
      ..[p + 3] = top
      ..[p + 4] = right
      ..[p + 5] = bottom
      ..[p + 6] = left
      ..[p + 7] = top
      ..[p + 8] = right
      ..[p + 9] = bottom
      ..[p + 10] = left
      ..[p + 11] = bottom;
    // Colours are stored as signed 32-bit integers.
    final int c = argb.toSigned(32);
    _colors.fillRange(_count * 6, _count * 6 + 6, c);
    _count++;
  }

  /// Adds [rect] in [color].
  void addRect(Rect rect, Color color) => add(rect.left, rect.top, rect.width, rect.height, color.toARGB32());

  void _grow() {
    final points = Float32List(_points.length * 2)..setRange(0, _count * 12, _points);
    final colors = Int32List(_colors.length * 2)..setRange(0, _count * 6, _colors);
    _points = points;
    _colors = colors;
  }

  /// Draws the rectangles added so far on [canvas] and empties the batch.
  void draw(Canvas canvas) {
    final Vertices? vertices = build();
    if (vertices != null) {
      drawMesh(canvas, vertices);
      vertices.dispose();
    }
  }

  /// The rectangles added so far as a mesh to keep and draw with
  /// [drawMesh] many times, or null if there are none. Empties the batch;
  /// the caller disposes the mesh.
  Vertices? build() {
    if (_count == 0) {
      return null;
    }
    final vertices = Vertices.raw(
      VertexMode.triangles,
      // The engine copies the data, so the arrays can be reused.
      Float32List.sublistView(_points, 0, _count * 12),
      colors: Int32List.sublistView(_colors, 0, _count * 6),
    );
    _count = 0;
    return vertices;
  }

  /// Draws a mesh from [build] on [canvas].
  static void drawMesh(Canvas canvas, Vertices mesh) => canvas.drawVertices(mesh, BlendMode.dst, _paint);

  /// Forgets the rectangles added so far.
  void clear() => _count = 0;
}

/// [color] with its alpha multiplied by [opacity], as `0xAARRGGBB`.
int fadeArgb(int color, double opacity) {
  final int a = ((color >>> 24) * opacity).round().clamp(0, 255);
  return (a << 24) | (color & 0xffffff);
}
