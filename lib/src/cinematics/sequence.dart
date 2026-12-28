/// Moves on to what comes next.
typedef Continue = void Function();

/// A step of a sequence, which calls `next` when done.
typedef Beat = void Function(Continue next);

/// A lazy sequence with a single outstanding continuation. A synchronous
/// acknowledgement loops here instead of growing the stack.
class Sequence {
  /// A sequence, abandoned when [isCurrent] turns false.
  Sequence({this.isCurrent});

  /// Whether the sequence is still relevant, such as the same map being shown.
  final bool Function()? isCurrent;
  int _generation = 0;

  /// Abandons the beats still to come.
  void cancel() => _generation++;

  /// Plays [beats] in order, then calls [then].
  void play(Iterable<Beat> beats, {Continue? then}) {
    final int token = ++_generation;
    final Iterator<Beat> iterator = beats.iterator;
    bool active() => token == _generation && (isCurrent?.call() ?? true);
    var draining = false;
    var ready = true;

    void drain() {
      if (draining || !active()) {
        return;
      }
      draining = true;
      try {
        while (ready && active()) {
          ready = false;
          if (!iterator.moveNext()) {
            if (active()) {
              then?.call();
            }
            return;
          }
          if (!active()) {
            return;
          }
          var used = false;
          iterator.current(() {
            if (used || !active()) {
              return;
            }
            used = true;
            ready = true;
            drain();
          });
        }
      } finally {
        draining = false;
      }
    }

    drain();
  }

  /// Children must own distinct presentation channels.
  static Beat parallel(Iterable<Beat> children) => (next) {
    final List<Beat> group = children.toList(growable: false);
    int left = group.length;
    if (left == 0) {
      return next();
    }
    for (final child in group) {
      var used = false;
      child(() {
        if (used) {
          return;
        }
        used = true;
        if (--left == 0) {
          next();
        }
      });
    }
  };
}
