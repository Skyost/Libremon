import 'package:flutter/widgets.dart';

/// A banner that slides in with the name of a new place, stays for [hold],
/// then slides back out.
///
/// It replays whenever [place] changes, unless [announce] is false, for
/// example when stepping straight back into the previous map or loading a
/// save. Put it at the top of a [Stack] over the field.
class LocationBanner extends StatefulWidget {
  /// A banner for [place], showing [child].
  const LocationBanner({
    super.key,
    required this.place,
    required this.child,
    this.announce = true,
    this.hold = const Duration(milliseconds: 2400),
    this.slide = const Duration(milliseconds: 260),
    this.from = const Offset(0, -1.4),
  });

  /// Identifies the place; a new value replays the banner.
  final Object place;

  /// The banner itself, such as a framed title.
  final Widget child;

  /// Whether a change of [place] shows the banner.
  final bool announce;

  /// How long the banner stays, or null to keep it until the next place.
  final Duration? hold;

  /// The duration of the slide in and out.
  final Duration slide;

  /// Where it slides from, as a fraction of its size.
  final Offset from;

  @override
  State<LocationBanner> createState() => _LocationBannerState();
}

class _LocationBannerState extends State<LocationBanner> with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(vsync: this);

  // Slide in, hold, then slide out, as one timeline without timers.
  double get _shown {
    final double t = _motion.value;
    final int slide = widget.slide.inMicroseconds;
    final Duration? hold = widget.hold;
    if (hold == null || slide == 0) {
      return Curves.easeOutCubic.transform(t);
    }
    final int total = slide * 2 + hold.inMicroseconds;
    final double at = t * total;
    if (at < slide) {
      return Curves.easeOutCubic.transform(at / slide);
    }
    if (at <= slide + hold.inMicroseconds) {
      return 1;
    }
    return 1 - Curves.easeInCubic.transform(((at - slide - hold.inMicroseconds) / slide).clamp(0.0, 1.0));
  }

  @override
  void initState() {
    super.initState();
    if (widget.announce) {
      _show();
    }
  }

  @override
  void didUpdateWidget(LocationBanner old) {
    super.didUpdateWidget(old);
    if (old.place != widget.place) {
      if (widget.announce) {
        _show();
      } else {
        _motion.stop();
        _motion.value = 0;
      }
    }
  }

  void _show() {
    final Duration? hold = widget.hold;
    if (hold == null && widget.from == Offset.zero) {
      _motion.value = 1;
      return;
    }
    _motion.duration = hold == null ? widget.slide : widget.slide * 2 + hold;
    _motion.forward(from: 0);
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, child) {
      final double shown = _shown;
      return shown <= 0 ? const SizedBox.shrink() : FractionalTranslation(translation: widget.from * (1 - shown), child: child);
    },
    child: widget.child,
  );
}
