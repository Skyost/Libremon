/// Ground contact determines drawing order within a plane. The tie break is
/// explicit for moving subjects. Decorations retain their authored order.
enum FieldOrder {
  /// Objects and decoration.
  scenery,

  /// A companion walking behind the player.
  follower,

  /// Other characters.
  resident,

  /// The player.
  player,
}

/// Collects paint callbacks, then draws them by level, depth and tie break.
class FieldLayers {
  final _entries = <({int z, double y, FieldOrder tie, int order, void Function() paint})>[];

  /// Adds [paint] at depth [y], on [level], with [tie] deciding equal depths.
  void add(double y, void Function() paint, {int level = 0, FieldOrder tie = FieldOrder.scenery}) {
    _entries.add((z: level, y: y, tie: tie, order: _entries.length, paint: paint));
  }

  /// Paints everything, back to front, then clears the list.
  void draw() {
    _entries.sort((a, b) {
      final int level = a.z.compareTo(b.z);
      if (level != 0) {
        return level;
      }
      final int depth = a.y.compareTo(b.y);
      if (depth != 0) {
        return depth;
      }
      final int priority = a.tie.index.compareTo(b.tie.index);
      return priority != 0 ? priority : a.order.compareTo(b.order);
    });
    try {
      for (final ({int order, void Function() paint, FieldOrder tie, double y, int z}) entry in _entries) {
        entry.paint();
      }
    } finally {
      clear();
    }
  }

  /// Removes everything without painting.
  void clear() => _entries.clear();
}
