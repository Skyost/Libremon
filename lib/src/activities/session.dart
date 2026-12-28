/// Why an activity returns control to the game.
enum SessionExit {
  /// Deadline reached.
  timeout,

  /// Final allowance spent.
  exhausted,

  /// A game-specific stop condition.
  forced,

  /// The player chose to leave.
  voluntary,

  /// The objective was reached.
  complete,
}

/// Temporary constraints with a clock supplied by the game. Check deadlines
/// at safe boundaries so an animation or battle can finish first.
class ActivitySession {
  /// [units] and [duration] are independently optional.
  ActivitySession(this.start, {this.duration, int? units}) : _remaining = units {
    if ((units != null && units < 0) || (duration?.isNegative ?? false)) {
      throw ArgumentError('Negative activity limit');
    }
  }

  /// Start time kept across saves.
  final DateTime start;

  /// Maximum elapsed duration.
  final Duration? duration;
  int? _remaining;
  SessionExit? _exit;

  /// Null for unlimited supplies.
  int? get remaining => _remaining;

  /// Committed exit reason.
  SessionExit? get exit => _exit;

  /// Remaining whole seconds, clamped if the clock moves backwards.
  int? seconds(DateTime now) {
    final Duration? limit = duration;
    if (limit == null) {
      return null;
    }
    return ((limit.inMicroseconds - now.difference(start).inMicroseconds).clamp(0, limit.inMicroseconds) / Duration.microsecondsPerSecond).ceil();
  }

  /// Read-only termination check.
  SessionExit? reason(DateTime now, {bool forced = false, bool complete = false}) =>
      _exit ??
      (forced
          ? SessionExit.forced
          : complete
          ? SessionExit.complete
          : _remaining == 0
          ? SessionExit.exhausted
          : seconds(now) == 0
          ? SessionExit.timeout
          : null);

  /// Spend only when the whole request fits.
  bool spend([int count = 1]) {
    if (count <= 0) {
      throw RangeError.value(count);
    }
    if (_exit != null || (_remaining != null && _remaining! < count)) {
      return false;
    }
    if (_remaining != null) {
      _remaining = _remaining! - count;
    }
    return true;
  }

  /// Restore the host once even when two termination callbacks fire.
  bool close(SessionExit why, void Function() restore) {
    if (_exit != null) {
      return false;
    }
    _exit = why;
    try {
      restore();
    } catch (_) {
      _exit = null;
      rethrow;
    }
    return true;
  }
}

/// Save the inactive members and original positions for a restricted party.
/// Active members retain any changes made while playing.
class PartyRestriction<T extends Object> {
  /// Recover the two pieces of the partition from a save.
  PartyRestriction(Iterable<int> indices, Iterable<T> inactive) : slots = List.unmodifiable(indices), reserve = List.unmodifiable(inactive) {
    if (slots.isEmpty || slots.toSet().length != slots.length || slots.any((i) => i < 0 || i >= slots.length + reserve.length)) {
      throw ArgumentError('Invalid party selection');
    }
  }

  /// Validate the selection before replacing the party.
  factory PartyRestriction.enter(List<T> party, List<int> indices, {bool Function(T)? eligible}) {
    final Set<int> picks = indices.toSet();
    final selected = <T>[for (final int i in indices) party[i]];
    if (eligible != null && !selected.every(eligible)) {
      throw ArgumentError('Ineligible member');
    }
    final result = PartyRestriction<T>(indices, [
      for (final (i, p) in party.indexed)
        if (!picks.contains(i)) p,
    ]);
    party
      ..clear()
      ..addAll(selected);
    return result;
  }

  /// Positions in selection order.
  final List<int> slots;

  /// Remaining members in the original order.
  final List<T> reserve;

  /// Restore the lineup after the temporary activity.
  void restore(List<T> party) {
    if (party.length != slots.length) {
      throw StateError('Active team size changed');
    }
    final active = <int, T>{for (final (i, slot) in slots.indexed) slot: party[i]};
    int j = 0;
    final restored = <T>[for (int i = 0; i < slots.length + reserve.length; i++) active[i] ?? reserve[j++]];
    party
      ..clear()
      ..addAll(restored);
  }
}
