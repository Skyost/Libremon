import 'dart:math';
import 'dart:ui';

/// A 7 × 7 pixel icon shown in a speech bubble above a character. Each row
/// is a bit mask, the most significant of the seven bits on the left.
class EmoteGlyph {
  /// A 7 × 7 glyph: one bit mask per row, and its colour.
  const EmoteGlyph(this.rows, this.color);

  /// One bit mask per row, the lowest bit on the right.
  final List<int> rows;

  /// The colour of the glyph.
  final Color color;

  static const _red = Color(0xffe34b56);
  static const _green = Color(0xff259e7a);
  static const _blue = Color(0xff5682c9);
  static const _ink = Color(0xff363957);

  /// Affection.
  static const heart = EmoteGlyph([54, 127, 127, 62, 28, 8, 0], _red);

  /// Joy.
  static const happy = EmoteGlyph([0, 34, 85, 0, 65, 62, 0], _green);

  /// Delight or discovery.
  static const sparkle = EmoteGlyph([8, 42, 28, 119, 28, 42, 8], _red);

  /// Sadness.
  static const sad = EmoteGlyph([0, 20, 20, 0, 28, 34, 0], _blue);

  /// Silence or hesitation.
  static const ellipsis = EmoteGlyph([0, 0, 0, 85, 0, 0, 0], _ink);

  /// Annoyance.
  static const upset = EmoteGlyph([0, 34, 85, 0, 28, 34, 0], _blue);

  /// Humming.
  static const music = EmoteGlyph([15, 9, 15, 8, 56, 56, 16], _green);

  /// Puzzlement.
  static const question = EmoteGlyph([28, 34, 2, 12, 8, 0, 8], _blue);

  /// Surprise, such as being spotted.
  static const exclamation = EmoteGlyph([8, 28, 28, 8, 8, 0, 8], _red);

  /// Shock.
  static const shock = EmoteGlyph([54, 54, 8, 62, 42, 62, 0], _blue);

  /// A drop of sweat, for embarrassment or effort.
  static const drop = EmoteGlyph([0, 15, 31, 55, 47, 24, 32], Color(0xffe69725));
}

/// How far a bubble has popped, from 0 to 1, [age] seconds after it appears.
/// It grows quickly, stays, then shrinks during the last 0.21 s of [life].
double emotePop(double age, {double life = 2.65}) => min(1.0, age * 8) * (1 - (age - (life - .21)).clamp(0, .21) / .21);

/// Paints a speech bubble whose tail points at [anchor], usually the top of
/// the head. [scale] is the size of one bubble pixel. With [tailLeft] the
/// tail sits on the left, for a character facing down.
void paintEmote(
  Canvas canvas,
  Offset anchor,
  EmoteGlyph glyph, {
  double pop = 1,
  double scale = 1,
  bool tailLeft = false,
  Color outline = const Color(0xff363957),
  Color fill = const Color(0xfffffdf4),
}) {
  if (pop <= 0) {
    return;
  }
  canvas.save();
  canvas.translate(anchor.dx, anchor.dy - (10 + 2 * pop) * scale);
  canvas.scale(scale * pop);
  final p = Paint()..isAntiAlias = false;
  void box(int x, int y, int w, int h, Color color) => canvas.drawRect(Rect.fromLTWH(x * 1.0, y * 1.0, w * 1.0, h * 1.0), p..color = color);
  for (final d in [0, 1]) {
    final c = d == 0 ? outline : fill;
    box(-10 + d, -5, 20 - 2 * d, 10, c);
    box(-8, -7 + d, 16, 14 - 2 * d, c);
    box(-9 + d, -6 + d, 18 - 2 * d, 12 - 2 * d, c);
    for (var y = 0; y < 4 - d; y++) {
      box((tailLeft ? -3 : 1) + y + d, y + 6 - d, 6 - y - 2 * d, 1, c);
    }
  }
  for (var y = 0; y < glyph.rows.length; y++) {
    for (var x = 0; x < 7; x++) {
      if (glyph.rows[y] & (64 >> x) != 0) {
        box(x - 3, y - 3, 1, 1, glyph.color);
      }
    }
  }
  canvas.restore();
}

/// A ring of sparks rising around [center], for actions such as cutting,
/// smashing or pushing. [progress] runs from 0 to 1.
void paintActionBurst(
  Canvas canvas,
  Offset center,
  Color color, {
  required double progress,
  double scale = 1,
}) {
  final u = progress;
  if (u <= 0 || u >= 1) {
    return;
  }
  final pen = Paint()..isAntiAlias = false;
  final double intensity = sin(pi * u);
  for (var i = 0; i < 12; i++) {
    final double angle = i * pi / 6 + u * .7;
    final ray = Offset(cos(angle), sin(angle) * .46);
    final double radius = scale * (11 + u * (12 + i % 4 * 3));
    final Offset at = center + ray * radius - Offset(0, scale * u * (8 + i % 3 * 5));
    final double dot = scale * (1.3 + i % 3 * .72) * intensity;
    pen.color = (i.isEven ? const Color(0xfffffff6) : color).withValues(alpha: intensity);
    canvas.drawRect(Rect.fromCenter(center: at, width: dot, height: dot * 2.4), pen);
  }
}
