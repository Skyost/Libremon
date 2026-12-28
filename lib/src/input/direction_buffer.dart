/// Last pressed direction wins. Taps during a step survive key-up until read.
class DirectionBuffer<D extends Object> {
  /// A buffer that turns in place when a direction is released within [turnDelay] seconds.
  DirectionBuffer({this.turnDelay = .1}) : assert(turnDelay >= 0, 'The turn delay cannot be negative');

  /// Seconds a press must last to walk instead of turning.
  final double turnDelay;

  /// Directions held, the latest last.
  final held = <D>[];

  /// A short press waiting to be used.
  D? buffered;
  double _remaining = 0;
  bool _turned = false;

  /// Records a press of [direction] while the character faces [facing].
  void press(D direction, {required D facing}) {
    held
      ..remove(direction)
      ..add(direction);
    buffered = direction;
    _remaining = direction == facing ? 0 : turnDelay;
    _turned = false;
  }

  /// Forgets every press.
  void clear() {
    held.clear();
    buffered = null;
    _remaining = 0;
    _turned = false;
  }

  /// Report expiry exactly once, including when a step is still animating.
  bool advance(double seconds) {
    if (_remaining <= 0 || seconds <= 0) {
      return false;
    }
    _remaining = (_remaining - seconds).clamp(0, turnDelay);
    return _remaining == 0;
  }

  /// The next move, and whether it only turns to face it. After a turn, returns null until
  /// [turnDelay] has passed since the press, so it is safe to call on every frame.
  ({D direction, bool turnOnly})? consume(D facing) {
    final D? direction = held.lastOrNull ?? buffered;
    if (direction == null) {
      return null;
    }
    if (_turned && _remaining > 0 && direction == facing) {
      return null;
    }
    buffered = null;
    final bool turn = direction != facing && (_remaining > 0 || held.isEmpty);
    _turned = turn;
    if (!turn) {
      _remaining = 0;
    }
    return (direction: direction, turnOnly: turn);
  }
}
