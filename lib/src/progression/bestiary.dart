/// Restrict disclosure of information about undiscovered species.
enum Discovery {
  /// Include the entire catalogue.
  all,

  /// Include every observed species.
  seen,

  /// Include every acquired species.
  owned,

  /// Include observed species that have yet to be acquired.
  wanted,
}

/// Collection progress across any number of regional catalogues.
class Bestiary<S extends Object> {
  /// Species encountered so far.
  final seen = <S>{};

  /// Species acquired at least once.
  final owned = <S>{};

  /// Form IDs by species.
  final variants = <S, Set<int>>{};

  /// Track a sighting or acquisition. True for the first of that kind.
  bool record(S species, {bool acquired = false, int? variant}) {
    final bool first = seen.add(species);
    if (variant != null) {
      (variants[species] ??= {}).add(variant);
    }
    return acquired ? owned.add(species) : first;
  }

  /// Clear discovery history.
  void clear() {
    owned.clear();
    seen.clear();
    variants.clear();
  }

  /// Filter a catalogue and sort the result without changing the source.
  List<S> query(Iterable<S> catalog, {Discovery filter = Discovery.all, bool Function(S)? where, Comparator<S>? compare, Comparator<S>? tieBreak}) {
    final List<S> entries = catalog.where((s) {
      final bool known = switch (filter) {
        Discovery.all => true,
        Discovery.seen => seen.contains(s),
        Discovery.owned => owned.contains(s),
        Discovery.wanted => seen.contains(s) && !owned.contains(s),
      };
      return known && (where?.call(s) ?? true);
    }).toList();
    if (compare != null || tieBreak != null) {
      entries.sort((a, b) {
        final int primary = compare?.call(a, b) ?? 0;
        return primary == 0 ? tieBreak?.call(a, b) ?? 0 : primary;
      });
    }
    return entries;
  }
}

/// Reverse indices for locations and evolution families. Building the
/// index never calls an encounter generator or advances the game clock.
class SpeciesIndex<S extends Object, H extends Object> {
  /// Known locations by species.
  final entries = <S, Set<H>>{};

  /// Immediate predecessors.
  final parents = <S, Set<S>>{};

  /// Immediate successors.
  final children = <S, Set<S>>{};

  /// Associate a species with a location.
  void habitat(S species, H location) => (entries[species] ??= {}).add(location);

  /// Register a directed relationship in both indices.
  void evolution(S from, S to) {
    (parents[to] ??= {}).add(from);
    (children[from] ??= {}).add(to);
  }

  /// All related species, including the starting species, even in cyclic data.
  Set<S> family(S species) {
    final result = <S>{species};
    final queue = <S>[species];
    for (var i = 0; i < queue.length; i++) {
      final S member = queue[i];
      for (final S other in [...?parents[member], ...?children[member]]) {
        if (result.add(other)) {
          queue.add(other);
        }
      }
    }
    return result;
  }
}
