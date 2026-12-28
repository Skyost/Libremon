/// Pixel courses shared by offline atlas compilers and live terrain painters.
/// The palette and the drawing callback agree on the packed colour format.
mixin BoardPattern {
  /// One board including its seam, in a 32-pixel cell.
  static const int pitch = 8;

  /// Main plank colour.
  int get face;

  /// Darker alternate plank colour.
  int get dark;

  /// Upper highlight.
  int get rim;

  /// Lines and knots.
  int get grain;

  /// Board joints and nail heads.
  int get seam;

  /// Emit rectangles in cell-local coordinates, rotating the entire pattern
  /// (including nails and grain) when [vertical] is true.
  void draw(int seed, void Function(int, int, int, int, int) put, {bool vertical = false}) {
    void stroke(int x, int y, int w, int h, int rgb) {
      if (vertical) {
        put(y, x, h, w, rgb);
      } else {
        put(x, y, w, h, rgb);
      }
    }

    put(0, 0, 32, 32, seam);
    for (int y = 0; y < 32; y += pitch) {
      final int k = (seed * 13 + y ~/ pitch * 7) & 0x7fffffff;
      stroke(0, y, 32, pitch - 1, k % 3 == 0 ? dark : face);
      stroke(0, y, 32, 1, rim);
      stroke(5 + k % 7, y + 3, 8 + (k * 3) % 8, 1, grain);
      stroke(9 + (k * 5) % 11, y + 5, 4 + k % 4, 1, grain);
      if (k % 5 == 1) {
        stroke(10, y + 2, 5, 1, grain);
        stroke(11, y + 3, 3, 1, seam);
        stroke(10, y + 4, 5, 1, grain);
      }
      for (final x in const [2, 29]) {
        stroke(x, y + 3, 1, 2, seam);
        stroke(x, y + 2, 1, 1, rim);
      }
    }
  }
}
