import 'dart:math';

/// Returns a score for a compatible pair. A universal donor can pair
/// with either sex, including a sexless partner, but never another donor.
int breedingScore<G>({
  required Iterable<G> first,
  required Iterable<G> second,
  required bool? femaleA,
  required bool? femaleB,
  required bool related,
  required bool sameOwner,
  bool universalA = false,
  bool universalB = false,
  int low = 20,
  int medium = 50,
  int high = 70,
}) {
  if (universalA && universalB) {
    return 0;
  }
  if (!universalA && !universalB && (femaleA == null || femaleB == null || femaleA == femaleB || !first.any(second.contains))) {
    return 0;
  }
  return related ? (sameOwner ? medium : high) : (sameOwner ? low : medium);
}

/// Draw the base potential first. A forced attribute occupies one of
/// the inherited slots. Each attribute can only be inherited once.
List<int> inheritPotential(Random rng, List<List<int>> parents, {required int count, required int range, Map<int, int> forced = const {}}) {
  if (parents.isEmpty || range <= 0) {
    throw ArgumentError('Invalid parents or range');
  }
  final int length = parents.first.length;
  if (count < 0 || count > length || parents.any((p) => p.length != length) || forced.entries.any((e) => e.key < 0 || e.key >= parents.length || e.value < 0 || e.value >= length)) {
    throw ArgumentError('Invalid inheritance');
  }
  final List<int> values = List.generate(length, (_) => rng.nextInt(range));
  final List<int> pool = List.generate(length, (i) => i)..shuffle(rng);
  if (forced.isNotEmpty && count > 0) {
    final MapEntry<int, int> pick = forced.entries.elementAt(rng.nextInt(forced.length));
    values[pick.value] = parents[pick.key][pick.value];
    pool.remove(pick.value);
  }
  while (pool.length > length - count) {
    final int i = pool.removeLast();
    values[i] = parents[rng.nextInt(parents.length)][i];
  }
  return values;
}

/// Advance in party order, stopping at the first egg already ready.
T? incubate<T extends Object>(Iterable<T> eggs, {required int Function(T) remaining, required void Function(T, int) update, int pace = 1}) {
  if (pace < 0) {
    throw ArgumentError.value(pace);
  }
  for (final T egg in eggs) {
    final int n = remaining(egg);
    if (n <= 0) {
      return egg;
    }
    update(egg, max(0, n - pace));
  }
  return null;
}
