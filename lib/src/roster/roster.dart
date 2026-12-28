import 'dart:collection';

/// The two collections of slots in a roster.
enum Compartment {
  /// Members travelling in the active party.
  team,

  /// Members kept in storage.
  reserve,
}

/// Stable slot numbers even when there are gaps.
class RosterSlot {
  /// Address a slot in the active party.
  const RosterSlot.team(this.index) : compartment = Compartment.team;

  /// Address a slot in storage.
  const RosterSlot.reserve(this.index) : compartment = Compartment.reserve;

  /// Which collection contains this slot.
  final Compartment compartment;

  /// Zero-based position within the collection.
  final int index;
}

/// Transfers and swaps are validated against the whole resulting team
/// before either slot is changed. Identity can be independent of species.
class Roster<T extends Object> {
  /// Set capacities, optional initial occupants and the identity function.
  Roster({
    required int teamSize,
    required int reserveSize,
    Iterable<T?>? team,
    Iterable<T?>? reserve,
    Object Function(T)? idOf,
    this.validTeam,
  }) : _team = List.filled(teamSize, null),
       _reserve = List.filled(reserveSize, null),
       _idOf = idOf ?? ((member) => member) {
    if (teamSize < 1) {
      throw ArgumentError.value(teamSize);
    }
    if (team != null) {
      _team.setAll(0, team);
    }
    if (reserve != null) {
      _reserve.setAll(0, reserve);
    }
    final ids = <Object>{};
    for (final T member in [..._team, ..._reserve].whereType<T>()) {
      if (!ids.add(_idOf(member))) {
        throw ArgumentError('Duplicate member');
      }
    }
    if (!_valid(_team)) {
      throw ArgumentError('Invalid team');
    }
  }

  final List<T?> _team;
  final List<T?> _reserve;
  final Object Function(T) _idOf;

  /// Optional invariant checked on the proposed non-empty slots in order.
  final bool Function(List<T>)? validTeam;

  /// Read-only view of party slots, including gaps.
  List<T?> get team => UnmodifiableListView(_team);

  /// Read-only view of storage slots, including gaps.
  List<T?> get reserve => UnmodifiableListView(_reserve);
  bool _valid(List<T?> slots) => validTeam?.call(List<T>.unmodifiable(slots.whereType<T>())) ?? true;
  List<T?> _slots(RosterSlot slot) => slot.compartment == Compartment.team ? _team : _reserve;

  /// Occupant of the addressed slot, or null for a vacancy.
  T? operator [](RosterSlot slot) => _slots(slot)[slot.index];

  /// Place a new member in the team, then in reserve if needed.
  RosterSlot? add(T member, {bool reserveOnly = false}) {
    final Object id = _idOf(member);
    if ([..._team, ..._reserve].whereType<T>().any((e) => _idOf(e) == id)) {
      return null;
    }
    final int free = _team.indexOf(null);
    if (!reserveOnly && free >= 0 && _valid([..._team]..[free] = member)) {
      _team[free] = member;
      return RosterSlot.team(free);
    }
    final int space = _reserve.indexOf(null);
    if (space < 0) {
      return null;
    }
    _reserve[space] = member;
    return RosterSlot.reserve(space);
  }

  /// Move into a free slot, or exchange occupants when swap is enabled.
  bool move(RosterSlot from, RosterSlot to, {bool swap = false}) {
    final T? source = this[from];
    final T? target = this[to];
    if (source == null || target != null && !swap) {
      return false;
    }
    final List<T?> next = [..._team];
    if (from.compartment == Compartment.team) {
      next[from.index] = target;
    }
    if (to.compartment == Compartment.team) {
      next[to.index] = source;
    }
    if (!_valid(next)) {
      return false;
    }
    _slots(from)[from.index] = target;
    _slots(to)[to.index] = source;
    return true;
  }

  /// Release an occupant if the resulting team remains valid.
  T? remove(RosterSlot from) {
    final T? member = this[from];
    if (member == null) {
      return null;
    }
    if (from.compartment == Compartment.team && !_valid([..._team]..[from.index] = null)) {
      return null;
    }
    _slots(from)[from.index] = null;
    return member;
  }
}
