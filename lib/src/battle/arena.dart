/// Stable positions with replaceable combatants [F] and roster members [M].
/// A side can share one roster or delegate a position to a guest trainer.
final class BattleArena<F extends Object, M extends Object> {
  /// Positions are numbered consecutively in side order, starting at zero.
  BattleArena(List<int> sizes, {required this.member, required this.available})
    : rosters = List.generate(sizes.length, (_) => <M>[], growable: false),
      _sides = [
        for (final (side, count) in sizes.indexed)
          for (int i = 0; i < count; i++) side,
      ] {
    if (sizes.isEmpty || sizes.any((n) => n <= 0)) {
      throw ArgumentError.value(sizes, 'sizes');
    }
  }

  /// Permanent identity of a combatant, even after it changes form.
  final M Function(F) member;

  /// Whether a benched member is fit for battle.
  final bool Function(M) available;

  final List<int> _sides;

  /// Shared roster of each side.
  final List<List<M>> rosters;

  /// Optional private roster keyed by position.
  final overrides = <int, List<M>>{};

  /// Occupied positions, in entry order. Replacing a position preserves its order.
  final active = <int, F>{};

  /// Side that controls [slot].
  int side(int slot) => _sides[slot];

  /// Roster from which replacements for [slot] must be selected.
  List<M> teamOf(int slot) => overrides[slot] ?? rosters[side(slot)];

  /// Install a new occupant. Entry effects can be run after an entire batch.
  F? enter(int slot, F fighter) {
    RangeError.checkValidIndex(slot, _sides, 'slot');
    final F? previous = active[slot];
    active[slot] = fighter;
    return previous;
  }

  /// A pending action belongs to a specific occupant, not its replacement.
  bool occupies(int slot, F fighter) => identical(active[slot], fighter);

  /// Available members excluding all active combatants, including guest slots.
  Iterable<M> reserves(int slot) => teamOf(slot).where(_ready);

  bool _ready(M candidate) => available(candidate) && !active.values.any((f) => member(f) == candidate);

  /// Validate a simultaneous switch without partially installing the group.
  /// Indices refer to the original roster, not the current bench order.
  Map<int, M> replacements(Map<int, int> selections) {
    if (selections.isEmpty) {
      throw ArgumentError('Empty replacement group');
    }
    final picked = <int, M>{};
    for (final MapEntry(key: slot, value: index) in selections.entries) {
      if (!active.containsKey(slot)) {
        throw ArgumentError.value(slot, 'slot');
      }
      final M candidate = teamOf(slot)[index];
      if (!_ready(candidate) || picked.containsValue(candidate)) {
        throw StateError('Unavailable replacement at $slot');
      }
      picked[slot] = candidate;
    }
    return picked;
  }
}
