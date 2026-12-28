/// Damage multipliers between elemental types, supplied by the game.
/// Pairs that are not listed are neutral.
class TypeChart<T extends Object> {
  /// A chart of [multipliers] by attacking and defending element.
  const TypeChart(this.multipliers);

  /// Multiplier of an attack of the first type against the second type.
  final Map<(T, T), double> multipliers;

  /// The multiplier of [attack] against [defense], 1 when not listed.
  double against(T attack, T defense) => multipliers[(attack, defense)] ?? 1;

  /// Combined multiplier against a defender with several types.
  double effectiveness(T attack, Iterable<T> defender) => defender.fold(1.0, (total, type) => total * against(attack, type));
}
