import 'dart:math';

/// Relationship between the source and potential recipients.
enum TargetGroup {
  /// Only the source of the action.
  self,

  /// Same side, excluding the source.
  teammates,

  /// Same side, including the source.
  allies,

  /// Actors on any opposing side.
  enemies,

  /// All actors except the source.
  others,

  /// Every eligible actor in the arena.
  everyone,
}

/// Filters the current arena on every selection, in stable slot order.
/// [teammates] excludes the source, [allies] includes it. If [count] is
/// supplied, sample without replacement, starting with a legal preferred target.
List<T> battleTargets<T extends Object>(
  Iterable<T> arena, {
  required T source,
  required Object Function(T) side,
  required TargetGroup group,
  bool Function(T)? eligible,
  T? preferred,
  int? count,
  Random? random,
}) {
  if (count != null && count < 0) {
    throw RangeError.value(count);
  }
  final Object own = side(source);
  final choices = <T>[];
  for (final T actor in arena.toSet()) {
    if (eligible?.call(actor) == false) {
      continue;
    }
    final same = side(actor) == own;
    final bool matches = switch (group) {
      TargetGroup.self => actor == source,
      TargetGroup.teammates => same && actor != source,
      TargetGroup.allies => same,
      TargetGroup.enemies => !same,
      TargetGroup.others => actor != source,
      TargetGroup.everyone => true,
    };
    if (matches) {
      choices.add(actor);
    }
  }
  if (count == null) {
    return choices;
  }
  final result = <T>[];
  if (count > 0 && preferred != null && choices.remove(preferred)) {
    result.add(preferred);
  }
  if (count >= choices.length + result.length) {
    return [...result, ...choices];
  }
  while (result.length < count) {
    final int index = random == null ? 0 : random.nextInt(choices.length);
    result.add(choices.removeAt(index));
  }
  return result;
}

/// Choose one legal target at execution time. Redirection uses the first
/// eligible redirector in game order. A preferred ally can be legal even if
/// spontaneous retargeting is restricted to opponents. A forced choice does
/// not consume a draw when only one fallback is possible.
T? resolveTarget<T extends Object>(
  Iterable<T> candidates, {
  T? preferred,
  bool Function(T)? eligible,
  bool Function(T)? redirects,
  bool Function(T)? fallback,
  Random? random,
}) {
  final choices = <T>[];
  T? selected;
  for (final T candidate in candidates) {
    if (eligible?.call(candidate) == false) {
      continue;
    }
    if (redirects?.call(candidate) ?? false) {
      return candidate;
    }
    if (candidate == preferred) {
      selected = candidate;
    }
    if (fallback?.call(candidate) ?? true) {
      choices.add(candidate);
    }
  }
  if (selected != null || choices.isEmpty) {
    return selected;
  }
  return choices.length == 1 || random == null ? choices.first : choices[random.nextInt(choices.length)];
}

/// Lazy, zero-based strike indices for a single target. The caller completes
/// all reactions before asking for the next index. Accuracy checks for repeat
/// hits only run while both combatants remain eligible.
Iterable<int> strikeSequence(
  int count, {
  required bool Function() targetReady,
  required bool Function() sourceReady,
  bool Function(int index)? repeat,
  bool requireSourceOnFirst = true,
}) sync* {
  for (int i = 0; i < count; i++) {
    if (!targetReady() || (i > 0 || requireSourceOnFirst) && !sourceReady()) {
      break;
    }
    if (i > 0 && repeat?.call(i) == false) {
      break;
    }
    yield i;
  }
}
