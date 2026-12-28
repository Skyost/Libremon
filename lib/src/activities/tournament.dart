/// A series may be interrupted between rounds. Commit after evaluating
/// first-time awards against the previous record.
class TournamentStreak {
  /// Current number of uninterrupted wins.
  int wins = 0;

  /// Longest committed run.
  int best = 0;

  /// Count a victory before awarding prizes.
  void win() => wins++;

  /// Update the record and report whether this win ends a set.
  bool commit(int length) {
    if (length <= 0) {
      throw ArgumentError.value(length);
    }
    if (wins > best) {
      best = wins;
    }
    return wins > 0 && wins % length == 0;
  }

  /// Start over, keeping the best result.
  void reset() {
    wins = 0;
  }
}

/// Category restrictions used for a tournament team.
enum TeamClause {
  /// No restriction.
  any,

  /// Each category may be represented once.
  distinct,

  /// Everyone must share the same category.
  matching,
}

/// Combines a format's team size, individual eligibility, category and equipment rules.
class TournamentEntry<T extends Object> {
  /// Define rules for selecting entrants.
  const TournamentEntry({required this.size, required this.group, this.eligible, this.equipment, this.clause = TeamClause.distinct}) : assert(size > 0, 'Expected size > 0');

  /// Required team size.
  final int size;

  /// Category key for each entrant.
  final Object Function(T) group;

  /// How categories may be combined.
  final TeamClause clause;

  /// Optional eligibility test for each entrant.
  final bool Function(T)? eligible;

  /// Unique equipment key, or null for unrestricted equipment.
  final Object? Function(T)? equipment;

  /// Remaining legal candidates after the current picks.
  List<T> choices(Iterable<T> pool, List<T> picked) {
    if (picked.length >= size) {
      return <T>[];
    }
    final List<T> candidates = pool.where((p) => !picked.contains(p) && (eligible?.call(p) ?? true)).toList();
    return candidates.where((p) {
      final Object? item = equipment?.call(p);
      if (item != null && picked.any((m) => equipment!(m) == item)) {
        return false;
      }
      return switch (clause) {
        TeamClause.distinct => !picked.any((m) => group(m) == group(p)),
        TeamClause.matching => picked.isEmpty ? candidates.where((m) => group(m) == group(p)).length >= size : group(p) == group(picked.first),
        TeamClause.any => true,
      };
    }).toList();
  }

  /// Whether at least one full, legal selection exists.
  bool canEnter(Iterable<T> pool) {
    bool search(List<T> team) {
      if (team.length == size) {
        return true;
      }
      return choices(pool, team).any((m) => search([...team, m]));
    }

    return search(<T>[]);
  }
}
