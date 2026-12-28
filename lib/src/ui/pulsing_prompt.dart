import 'package:flutter/widgets.dart';

/// A gently pulsing prompt, such as "Press Enter".
class PulsingPrompt extends StatefulWidget {
  /// Pulses [child] every [period], down to [lowest] opacity.
  const PulsingPrompt({
    super.key,
    required this.child,
    this.period = const Duration(milliseconds: 980),
    this.lowest = .68,
  });

  /// What pulses.
  final Widget child;

  /// The length of one fade, out or in.
  final Duration period;

  /// The lowest opacity.
  final double lowest;
  @override
  State<PulsingPrompt> createState() => _PulsingPromptState();
}

class _PulsingPromptState extends State<PulsingPrompt> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: widget.period,
    lowerBound: widget.lowest,
    upperBound: 1,
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _pulse, child: widget.child);
}
