import 'dart:ui';

/// Bands are measured relative to a 32-pixel pose. Both colour and
/// depth consume the exact same source, destination and opacity.
abstract final class Occlusion {
  // Keep the post out of the hat and eyes. Fade it back in over the
  // collar, without softening the silhouette at shoe level.
  /// The fade of a pole: `(from, to, alpha)` bands in pixels from the top.
  static const pole = [(0, 23, 245), (23, 24, 215), (24, 25, 128), (25, 26, 56)];
  // Let the post show through progressively below the face. The shoes
  // stay behind it, without a sharp horizontal cut across the torso.
  /// The fade of a lantern post.
  static const lantern = [
    (0, 16, 248),
    (16, 18, 230),
    (18, 20, 198),
    (20, 22, 152),
    (22, 24, 96),
    (24, 26, 44),
  ];

  /// The fade of a roof edge.
  static const roof = [(0, 12, 208), (12, 15, 168), (15, 17, 108), (17, 19, 52)];

  /// The fade of a tree crown.
  static const foliage = [(0, 24, 245), (24, 25, 200), (25, 26, 125), (26, 27, 60)];

  /// How much of a lantern [bulb] stays visible over [actor], from 0 to 1.
  static double bulbVisibility(Rect actor, Offset bulb) {
    if (actor.isEmpty) {
      return 1;
    }
    final head = Offset(actor.center.dx, actor.top + actor.height * .32);
    final double u = (((head - bulb).distance / actor.height - .12) / .56).clamp(0.0, 1.0);
    return u * u * (3 - 2 * u);
  }

  /// The rows [start] to [end] of [r], in 32nds of its height.
  static Rect band(Rect r, int start, int end) => Rect.fromLTRB(r.left, r.top + r.height * start / 32, r.right, r.top + r.height * end / 32);
}
