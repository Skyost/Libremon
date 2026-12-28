import 'package:flutter/widgets.dart';

import 'package:libremon/src/dialogue/text_reveal.dart';

/// A dialogue box revealing [reveal] letter by letter. Drive the reveal
/// with [TextReveal.tick] from the game loop; a tap calls [onAdvance].
///
/// The hidden part of the page is laid out transparently, so words never
/// jump from one line to the next while they appear.
class DialogueBox extends StatelessWidget {
  /// A box showing [reveal].
  const DialogueBox({
    super.key,
    required this.reveal,
    required this.style,
    this.onAdvance,
    this.speaker,
    this.decoration = const BoxDecoration(
      color: Color(0xf2fbf7ea),
      border: Border.fromBorderSide(BorderSide(color: Color(0xff2b3440), width: 3)),
      borderRadius: BorderRadius.all(Radius.circular(10)),
    ),
    this.padding = const EdgeInsets.fromLTRB(18, 12, 34, 12),
    this.prompt,
  });

  /// The text being revealed.
  final TextReveal reveal;

  /// The style of the text.
  final TextStyle style;

  /// Called when the player taps the box.
  final VoidCallback? onAdvance;

  /// The name shown above the text, if any.
  final String? speaker;

  /// The background of the box.
  final Decoration decoration;

  /// The space around the text.
  final EdgeInsets padding;

  /// Shown at the bottom right once the page is complete. Receives the
  /// blinking frame from [TextReveal.cursor]. Defaults to a small arrow.
  final Widget Function(int frame)? prompt;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onAdvance,
    child: DecoratedBox(
      decoration: decoration,
      child: LayoutBuilder(
        builder: (_, constraints) {
          final double width = (constraints.maxWidth - padding.horizontal).clamp(1.0, double.infinity);
          return ListenableBuilder(
            listenable: reveal,
            builder: (_, _) {
              reveal.layout(style, width);
              final int lines = reveal.linesPerPage;
              final double height = (style.fontSize ?? 14) * (style.height ?? 1.2) * lines;
              return Stack(
                children: [
                  Padding(
                    padding: padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (speaker case final name?) Text(name, style: style.copyWith(fontWeight: FontWeight.bold)),
                        SizedBox(
                          height: height,
                          width: width,
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: reveal.visible),
                                TextSpan(
                                  text: reveal.hidden,
                                  style: const TextStyle(color: Color(0x00000000), shadows: []),
                                ),
                              ],
                            ),
                            style: style,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (reveal.complete)
                    Positioned(
                      right: 12,
                      bottom: 10,
                      child: prompt?.call(reveal.cursor) ?? _Arrow(reveal.cursor, style.color),
                    ),
                ],
              );
            },
          );
        },
      ),
    ),
  );
}

class _Arrow extends StatelessWidget {
  const _Arrow(this.frame, this.color);
  final int frame;
  final Color? color;
  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, frame == 1 ? 2 : 0),
    child: CustomPaint(
      size: const Size(12, 8),
      painter: _Triangle(color ?? const Color(0xff303445)),
    ),
  );
}

class _Triangle extends CustomPainter {
  const _Triangle(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close(),
    Paint()..color = color,
  );
  @override
  bool shouldRepaint(_Triangle old) => old.color != color;
}
