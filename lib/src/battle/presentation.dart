/// Successful impacts per position for a single animation. Subclass to carry
/// a game's move, element, sound or other presentation identifiers.
class ImpactTrace {
  /// Begin a fresh animation.
  ImpactTrace(int positions) : hits = List.filled(positions, 0);

  /// Restore a separate copy of the counts in a recording.
  ImpactTrace.restore(Iterable<int> counts) : hits = List.of(counts, growable: false) {
    if (hits.any((n) => n < 0)) {
      throw ArgumentError.value(counts, 'counts');
    }
  }

  /// Live impact counters, in slot order.
  final List<int> hits;

  /// Slots reached by at least one successful hit.
  Iterable<int> get targets => [
    for (final (i, n) in hits.indexed)
      if (n > 0) i,
  ];

  /// Freeze the current counts for playback or a move result.
  List<int> snapshot() => List.unmodifiable(hits);
}

/// Projects a game event stream onto the current animation and message.
/// The game decides which events are real hits, excluding e.g. recoil.
/// Message payloads can be locale-independent tokens for later rendering.
final class BattleProjection<E, H extends ImpactTrace, M extends Object> {
  /// Map events in order. Return null from a mapper for unrelated events.
  BattleProjection({required this.clears, required this.starts, required this.hit, required this.message});

  /// Reset on every attempted action, including failed attempts.
  final bool Function(E) clears;

  /// Create the trace when the actual animation starts.
  final H? Function(E) starts;

  /// Identify the position of a successful hit.
  final int? Function(E) hit;

  /// Extract one cue for the message display.
  final M? Function(E) message;

  /// Active animation, also writable when loading a recording.
  H? impact;

  /// Most recent message, cleared when a new action begins.
  M? lastMessage;

  /// Receive a resolved signal exactly once, in causal order.
  void accept(E event) {
    if (clears(event)) {
      impact = null;
      lastMessage = null;
    }
    impact = starts(event) ?? impact;
    if (hit(event) case final int slot) {
      final H? current = impact;
      if (current == null) {
        throw StateError('Impact before animation start');
      }
      current.hits[slot]++;
    }
    lastMessage = message(event) ?? lastMessage;
  }
}
