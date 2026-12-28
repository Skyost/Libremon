import 'dart:math';

/// One named adjustment, recorded after rounding and clamping.
typedef DamageStep = ({String name, int before, int after});

/// Rounding applied separately to each modifier.
enum DamageRounding {
  /// Drop the fraction.
  down,

  /// Round to the closest integer, halfway up.
  nearest,

  /// Keep any positive fraction as another point.
  up,
}

/// Ordered integer arithmetic for both previews and actual damage.
/// Games own the formula, operation order, immunities and random draws.
final class DamagePipeline {
  /// Start with the game's base damage. Pass a list to collect a breakdown.
  DamagePipeline(int base, {this.trace}) : _value = RangeError.checkNotNegative(base, 'base');

  /// Optional destination. Omit it to skip allocating trace records.
  final List<DamageStep>? trace;
  int _value;

  /// The current nonnegative amount.
  int get value => _value;

  /// Replace the amount with a game-defined calculation.
  void set(String name, int amount) {
    RangeError.checkNotNegative(amount, 'amount');
    trace?.add((name: name, before: _value, after: amount));
    _value = amount;
  }

  /// Add a flat adjustment, clamped to zero.
  void add(String name, int amount) => set(name, max(0, _value + amount));

  /// Multiply by an exact ratio, with an optional lower bound for this step.
  void scale(String name, int numerator, {int denominator = 1, int minimum = 0, DamageRounding rounding = DamageRounding.down}) {
    RangeError.checkNotNegative(numerator, 'numerator');
    RangeError.checkNotNegative(minimum, 'minimum');
    if (denominator < 1) {
      throw ArgumentError.value(denominator, 'denominator');
    }
    final int product = _value * numerator;
    final int bias = switch (rounding) {
      DamageRounding.down => 0,
      DamageRounding.nearest => denominator ~/ 2,
      DamageRounding.up => denominator - 1,
    };
    set(name, max(minimum, (product + bias) ~/ denominator));
  }
}
