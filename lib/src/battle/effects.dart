/// An immutable status or field condition. Null duration lasts until dispelled.
/// Effects sharing a channel (e.g. weather or major ailment) are exclusive.
class BattleEffect<K extends Object, S extends Object> {
  /// Describe a persistent or timed effect on one collection.
  BattleEffect(this.id, {this.turns, this.channel, Map<S, int>? stages, Map<S, double>? factors})
    : stages = Map.unmodifiable(stages ?? <S, int>{}),
      factors = Map.unmodifiable(factors ?? <S, double>{}) {
    if (turns != null && turns! <= 0) {
      throw ArgumentError.value(turns);
    }
    if (this.factors.values.any((n) => n < 0 || !n.isFinite)) {
      throw ArgumentError('Invalid multiplier');
    }
  }

  /// Stable key used for refresh and removal.
  final K id;

  /// Optional group of mutually exclusive effects.
  final Object? channel;

  /// Number of ticks before expiry, or null for a persistent effect.
  final int? turns;

  /// Additions to base stat stages while this effect is active.
  final Map<S, int> stages;

  /// Multipliers applied after the stage calculation.
  final Map<S, double> factors;
}

/// Timers owned by a field position, a side or an individual. Attach one
/// instance to a stable slot to retain its schedule across substitutions.
class TurnEffects<K extends Object> {
  final _due = <K, int>{};
  final _interval = <K, int>{};

  /// Ticks remaining, or zero when absent.
  int operator [](K key) => _due[key] ?? 0;

  /// Arm a one-shot effect. Zero cancels the effect.
  void operator []=(K key, int turns) => schedule(key, turns);

  /// Run after [turns] ticks, optionally repeating every [interval] ticks.
  void schedule(K key, int turns, {int? interval}) {
    if (turns < 0 || (interval ?? 1) < 1) {
      throw ArgumentError('Invalid duration');
    }
    _interval.remove(key);
    if (turns == 0) {
      _due.remove(key);
    } else {
      _due[key] = turns;
      if (interval != null) {
        _interval[key] = interval;
      }
    }
  }

  /// Advance just one phase of a turn, reporting whether to fire.
  bool advance(K key) {
    final int? left = _due[key];
    if (left == null) {
      return false;
    }
    if (left > 1) {
      _due[key] = left - 1;
      return false;
    }
    if (_interval[key] case final int repeat) {
      _due[key] = repeat;
    } else {
      _due.remove(key);
    }
    return true;
  }

  /// Advance all entries once, collecting due keys before dispatch.
  List<K> endTurn() => _due.keys.toList().where(advance).toList();

  /// Copy timers without sharing future changes.
  TurnEffects<K> copy() => TurnEffects<K>()
    .._due.addAll(_due)
    .._interval.addAll(_interval);
}

/// One collection per combatant, side or field. The game decides when to
/// tick, which status prevents which action, and how to announce an expiry.
class BattleEffects<K extends Object, S extends Object> {
  /// Create an empty collection with a symmetric stage cap.
  BattleEffects({this.stageLimit = 6, this.stageScale = 2}) {
    if (stageLimit < 0 || stageScale <= 0 || !stageScale.isFinite) {
      throw ArgumentError('Invalid scale');
    }
  }

  /// Largest absolute effective stage for each stat.
  final int stageLimit;

  /// Denominator of the positive stage bonus and numerator of its inverse.
  final double stageScale;
  final _active = <K, BattleEffect<K, S>>{};
  final _turns = <K, int>{};
  final _stages = <S, int>{};

  /// Actions to dispatch at the end of the turn, separate from active modifiers.
  TurnEffects<K> get delayed => _delayed;
  TurnEffects<K> _delayed = TurnEffects<K>();

  /// Update both clocks. Dispatch due actions against the current occupant.
  ({List<K> due, List<K> expired}) endTurn() => (due: delayed.endTurn(), expired: tick());

  /// Fork the counters and base stages for an independent simulation.
  BattleEffects<K, S> copy() => BattleEffects<K, S>(stageLimit: stageLimit, stageScale: stageScale)
    .._delayed = delayed.copy()
    .._active.addAll(_active)
    .._turns.addAll(_turns)
    .._stages.addAll(_stages);

  /// Whether the given status or condition is active.
  bool has(K id) => _active.containsKey(id);

  /// Currently applied effect IDs in insertion order.
  Iterable<K> get active => _active.keys;

  /// Ticks left, or null for an absent or permanent effect.
  int? remaining(K id) => _turns[id];

  /// Reapplying an ID refreshes it. A different ID in an occupied channel
  /// requires explicit replacement.
  bool apply(BattleEffect<K, S> effect, {bool replace = false}) {
    if (effect.channel != null) {
      final BattleEffect<K, S>? conflict = _active.values.where((e) => e.id != effect.id && e.channel == effect.channel).firstOrNull;
      if (conflict != null) {
        if (!replace) {
          return false;
        }
        remove(conflict.id);
      }
    }
    _active[effect.id] = effect;
    if (effect.turns == null) {
      _turns.remove(effect.id);
    } else {
      _turns[effect.id] = effect.turns!;
    }
    return true;
  }

  /// Dispel the effect and discard its timer.
  bool remove(K id) {
    _turns.remove(id);
    return _active.remove(id) != null;
  }

  /// Advance all timers once and return the IDs that expired.
  List<K> tick() {
    final expired = <K>[];
    for (final K id in _turns.keys.toList()) {
      final int left = _turns[id]! - 1;
      if (left == 0) {
        remove(id);
        expired.add(id);
      } else {
        _turns[id] = left;
      }
    }
    return expired;
  }

  /// Change a base stage and return the signed change after clamping.
  int shift(S stat, int amount) {
    final int before = _stages[stat] ?? 0;
    final int after = (before + amount).clamp(-stageLimit, stageLimit);
    _stages[stat] = after;
    return after - before;
  }

  /// Effective stage including all active effects, within the configured cap.
  int stage(S stat) => _active.values.fold<int>(_stages[stat] ?? 0, (total, e) => total + (e.stages[stat] ?? 0)).clamp(-stageLimit, stageLimit);

  /// Apply the stage curve and all multiplicative effects to a base stat.
  double value(S stat, num base) {
    final int n = stage(stat);
    double result = base * (n < 0 ? stageScale / (stageScale - n) : (stageScale + n) / stageScale);
    for (final BattleEffect<K, S> effect in _active.values) {
      result *= effect.factors[stat] ?? 1;
    }
    return result;
  }

  /// Clear base stages while keeping active effects.
  void resetStages() => _stages.clear();
}
