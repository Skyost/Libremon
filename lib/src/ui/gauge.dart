import 'dart:math';

import 'package:flutter/widgets.dart';

/// The colour of a health bar: green, then amber below half, then red
/// below a fifth.
Color healthColor(
  double ratio, {
  Color high = const Color(0xff43c893),
  Color medium = const Color(0xffefa434),
  Color low = const Color(0xffeb5754),
}) => ratio <= .2
    ? low
    : ratio <= .5
    ? medium
    : high;

/// A bar that slides smoothly to [ratio], with a bevelled fill. A non-zero
/// value always shows a sliver, so a nearly empty bar never looks empty.
class Gauge extends StatelessWidget {
  /// A gauge filled to [ratio].
  const Gauge(
    this.ratio, {
    super.key,
    Color? color,
    this.height = 14,
    this.padding,
    this.frame = const Color(0xff263744),
    this.track = const Color(0xffedf1d9),
    this.duration = const Duration(milliseconds: 410),
  }) : _color = color;

  /// How full it is, from 0 to 1.
  final double ratio;

  /// Its height.
  final double height;

  /// Optional inset around the track, in logical pixels.
  final double? padding;
  final Color? _color;

  /// The colour of its border.
  final Color frame;

  /// The colour of its empty part.
  final Color track;

  /// How long a change of [ratio] takes to show.
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final Color color = _color ?? healthColor(ratio);
    return Container(
      height: height,
      padding: EdgeInsets.all(padding ?? (height > 10 ? 3 : 2)),
      color: frame,
      child: ColoredBox(
        color: track,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: ratio),
          duration: duration,
          builder: (_, value, _) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: value <= 0 ? 0 : max(.018, min(1, value)),
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, .28, .29, .88, 1],
                  colors: [
                    Color.lerp(color, const Color(0xff000000), .26)!,
                    color,
                    color,
                    Color.lerp(color, const Color(0xffffffff), .29)!,
                    color,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A slanted plate behind a combatant's name and gauges. [mirrored] flips
/// it, for the side facing the other way.
class PlatePainter extends CustomPainter {
  /// A name plate.
  const PlatePainter({
    this.mirrored = false,
    this.layers = const [
      (0, 6, Color(0x65132d39)),
      (0, 0, Color(0xff293844)),
      (4, 0, Color(0xff749595)),
      (8, 0, Color(0xfffcfbe6)),
      (10, 0, Color(0xfff3f5dd)),
    ],
  });

  /// Whether the plate points the other way, for the opposing side.
  final bool mirrored;

  /// From back to front: inset, vertical offset and colour.
  final List<(double, double, Color)> layers;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    if (mirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    for (final (d, offset, color) in layers) {
      final double right = size.width - d;
      final double base = size.height - d;
      final path = Path()
        ..moveTo(d, 12 + d)
        ..lineTo(12 + d, d)
        ..lineTo(right - 29, d)
        ..lineTo(right - 12, 17 + d)
        ..lineTo(right - 12, base - 22)
        ..lineTo(right, base - 10)
        ..lineTo(right, base)
        ..lineTo(d + 10, base)
        ..lineTo(d, base - 10)
        ..close();
      canvas.drawPath(path.shift(Offset(0, offset)), Paint()..color = color);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(PlatePainter old) => old.mirrored != mirrored || old.layers != layers;
}
