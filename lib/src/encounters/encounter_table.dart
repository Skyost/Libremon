import 'dart:math';

import 'package:libremon/src/time/ambience.dart';

/// A snapshot for one draw, including transient world events supplied by the game.
class EncounterContext {
  /// Capture local time, weather, event IDs and travel method.
  EncounterContext({
    required this.hour,
    this.weather = Weather.clear,
    Iterable<String> events = const [],
    this.method = 'walk',
  }) : events = Set.unmodifiable(events) {
    if (!hour.isFinite || hour < 0 || hour >= 24) {
      throw ArgumentError.value(hour);
    }
  }

  /// Fractional local hour in the half-open interval from 0 to 24.
  final double hour;

  /// Weather at the moment of the draw.
  final Weather weather;

  /// Snapshot of temporarily active event IDs.
  final Set<String> events;

  /// Game-defined encounter method, such as walking or fishing.
  final String method;

  /// Half-open local hours. A range like 20–4 crosses midnight.
  bool during(double start, double end) {
    if (!(start >= 0 && start < 24 && end >= 0 && end <= 24)) {
      throw ArgumentError('Invalid hour range');
    }
    return start <= end ? hour >= start && hour < end : hour >= start || hour < end;
  }
}

/// One weighted species and level range with optional eligibility.
class EncounterSlot<T extends Object> {
  /// Omit the upper level to always draw the minimum.
  EncounterSlot(
    this.species, {
    required this.weight,
    required this.minLevel,
    int? maxLevel,
    this.priority = 0,
    this.when,
  }) : maxLevel = maxLevel ?? minLevel {
    if (weight <= 0 || minLevel < 1 || this.maxLevel < minLevel) {
      throw ArgumentError('Invalid encounter slot');
    }
  }

  /// Game-defined species object or identifier.
  final T species;

  /// Relative probability among eligible slots of the same priority.
  final int weight;

  /// Lowest possible level.
  final int minLevel;

  /// Highest possible level, inclusive.
  final int maxLevel;

  /// Only the highest eligible priority participates in a draw.
  final int priority;

  /// Optional filter evaluated against the current snapshot.
  final bool Function(EncounterContext)? when;
}

/// Result of one successful draw.
typedef Encounter<T> = ({T species, int level});

/// Only the highest eligible priority participates. Slots at that priority
/// mix by weight, so events may replace the whole table or just add a species.
class EncounterTable<T extends Object> {
  /// Copy a table in deterministic draw order.
  EncounterTable(Iterable<EncounterSlot<T>> slots) : slots = List.unmodifiable(slots);

  /// All configured slots, including inactive ones.
  final List<EncounterSlot<T>> slots;

  /// Filter by current conditions and highest matching priority.
  List<EncounterSlot<T>> eligible(EncounterContext context) {
    final choices = <EncounterSlot<T>>[];
    for (final EncounterSlot<T> slot in slots) {
      if (slot.when?.call(context) == false) {
        continue;
      }
      if (choices.isNotEmpty && slot.priority < choices.first.priority) {
        continue;
      }
      if (choices.isNotEmpty && slot.priority > choices.first.priority) {
        choices.clear();
      }
      choices.add(slot);
    }
    return choices;
  }

  /// An empty pool consumes no randomness. Level ranges are inclusive.
  Encounter<T>? draw(EncounterContext context, Random random) {
    final List<EncounterSlot<T>> pool = eligible(context);
    if (pool.isEmpty) {
      return null;
    }
    final int total = pool.fold<int>(0, (n, s) => n + s.weight);
    int roll = random.nextInt(total);
    for (final EncounterSlot<T> slot in pool) {
      if (roll < slot.weight) {
        final int spread = slot.maxLevel - slot.minLevel;
        return (
          species: slot.species,
          level: slot.minLevel + (spread == 0 ? 0 : random.nextInt(spread + 1)),
        );
      }
      roll -= slot.weight;
    }
    throw StateError('Inconsistent weights');
  }
}
