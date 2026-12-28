import 'dart:math';

/// An ordered combination of effects. Every eligible effect runs once.
/// Use a positive result to charge for one use, even if several effects ran.
class ItemUse<T> {
  /// Rules can reject the entire use before any effect is applied.
  ItemUse(Iterable<bool Function(T)> effects, {this.allowed}) : _effects = List.unmodifiable(effects);
  final List<bool Function(T)> _effects;

  /// Eligibility of the target at the moment of use.
  final bool Function(T)? allowed;

  /// True when at least one effect changed the target.
  bool apply(T target) {
    if (!(allowed?.call(target) ?? true)) {
      return false;
    }
    var changed = false;
    for (final bool Function(T) effect in _effects) {
      if (effect(target)) {
        changed = true;
      }
    }
    return changed;
  }
}

/// Usable amount of a restorative, clipped at the upper bound.
int restoredAmount(int current, int maximum, int amount) => max(0, min(maximum - current, amount));

/// Restore a resource tracked by a deficit, such as spent technique points.
bool restoreSpent<K>(Map<K, int> spent, K key, int amount) {
  final int old = spent[key] ?? 0;
  if (amount <= 0 || old <= 0) {
    return false;
  }
  spent[key] = max(0, old - amount);
  return true;
}

/// Adjust an attribute under a shared budget. A negative change can first
/// bring an overtrained stat down to the maximum set for consumables.
bool adjustTraining(List<int> values, int slot, int delta, {required int limit, required int budget, bool trimExcess = false}) {
  final int old = values[slot];
  final int change = delta > 0 ? restoredAmount(old, limit, min(delta, budget - values.fold<int>(0, (sum, x) => sum + x))) : max(-old, delta);
  final int next = delta < 0 && trimExcess && old > limit ? limit : old + change;
  if (next == old) {
    return false;
  }
  values[slot] = next;
  return true;
}

/// A slot bound to a combatant. All transfers go through the calling game's
/// setter so suppression, temporary replacement and notifications stay local.
class EquipmentSlot<I extends Object> {
  /// [empty] denotes an unequipped slot.
  const EquipmentSlot({required this.read, required this.write, required this.empty});

  /// Inspect the current item.
  final I Function() read;

  /// Equip an item or clear the slot.
  final void Function(I) write;

  /// Empty value of this inventory.
  final I empty;

  /// Recheck the item when a deferred automatic effect reaches the front of the queue.
  bool canTrigger(I expected, {required bool active}) => active && expected != empty && read() == expected;

  /// Atomically decide eligibility before writing either slot.
  bool exchange(EquipmentSlot<I> other, {bool steal = false, bool Function(I mine, I theirs)? allowed}) {
    final I mine = read();
    final I theirs = other.read();
    if (steal && (mine != empty || theirs == other.empty) || !(allowed?.call(mine, theirs) ?? true)) {
      return false;
    }
    write(theirs == other.empty ? empty : theirs);
    other.write(mine == empty ? other.empty : mine);
    return true;
  }

  /// Consume exactly the expected item and remember it before clearing the slot.
  I consume(I expected, void Function(I) remember) {
    if (!canTrigger(expected, active: true)) {
      throw StateError('Item changed during consumption');
    }
    remember(expected);
    write(empty);
    return expected;
  }

  /// Restore a spent item if the slot is still empty.
  bool restore(I item) {
    if (read() != empty || item == empty) {
      return false;
    }
    write(item);
    return true;
  }
}
