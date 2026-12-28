import 'dart:math';

import 'package:libremon/src/battle/combat_pose.dart' show phase;
import 'package:libremon/src/field/facing.dart';

/// Visual treatment of a transfer, independent of collision and scripts.
enum PassageKind {
  /// Open, walk through and close.
  door,

  /// A slower climb.
  stairs,

  /// Direct transfer.
  warp,
}

/// Animation state shared by rendering and the simulation clock.
class PassageTimeline {
  /// Start at the approach to a portal.
  PassageTimeline(this.kind);

  /// Type of passage.
  final PassageKind kind;

  /// Elapsed seconds.
  double age = 0;

  /// Fraction of a step completed.
  double get step => kind == PassageKind.door ? phase(age, .16, .18) : phase(age, 0, kind == PassageKind.stairs ? .26 : .18);

  /// Door opening fraction.
  double get open => phase(age, 0, .16) * (1 - phase(age, .34, .15));

  /// Opacity of the screen fade.
  double get fade => kind == PassageKind.door ? phase(age, .41, .12) : phase(step, .48, .52);

  /// Whether control may transfer to the new scene.
  bool get finished => fade >= 1;

  /// Actor opacity while walking through the door.
  double get visibility => kind == PassageKind.door ? 1 - phase(step, .44, .54) : 1;
}

/// Commit one transfer, preserving the original orientation and event priority.
/// Plan arrival and save ownership on the source map before calling this.
void transferTo<K>(
  K target,
  (Cell, Facing) arrival, {
  required void Function(K, Cell, Facing, {required bool autosave}) warp,
  bool deferSave = false,
  void Function()? immediate,
  bool Function()? onEnter,
  void Function()? after,
}) {
  warp(target, arrival.$1, arrival.$2, autosave: !deferSave && immediate == null && after == null);
  if (immediate != null) {
    immediate();
    return;
  }
  if (!(onEnter?.call() ?? false)) {
    after?.call();
  }
}

/// Resolve a contextual interaction once, in terrain, actor, sign order.
/// A visible actor owns its action even if the same cell also has a sign.
bool interactAt<A extends Object, K extends Object>({
  required bool Function() terrain,
  required A? Function() actor,
  required K Function(A) faceAndRead,
  required K? Function() sign,
  required bool Function(K) story,
  required bool Function(K?) examine,
}) {
  if (terrain()) {
    return true;
  }
  final A? a = actor();
  final K? key = a == null ? sign() : faceAndRead(a);
  return key != null && story(key) || examine(key);
}

/// Resolve a traversal only when unlocked and a capable member is available.
({A user, Cell exit})? traversal<A extends Object>({required Cell from, required Cell? exit, required A? user, required bool unlocked, required bool Function(Cell, Cell) clear}) {
  if (exit == null || !unlocked || user == null || !clear(from, exit)) {
    return null;
  }
  return (user: user, exit: exit);
}

/// Select destinations on a regional map without depending on its artwork.
class RegionalAtlas<T extends Object> {
  /// Filter locked landmarks and, in travel mode, inaccessible destinations.
  RegionalAtlas(Iterable<T> places, {required this.center, required this.bounds, required this.canTravel, required bool Function(T) visible, bool travelOnly = false})
    : spots = List.unmodifiable(places.where((p) => visible(p) && (!travelOnly || canTravel(p))));

  /// Visible entries in deterministic navigation order.
  final List<T> spots;

  /// Marker anchor independent of the hit area.
  final Point<double> Function(T) center;

  /// Area covered by the label or marker.
  final Rectangle<num> Function(T) bounds;

  /// Checks current visitation and story requirements.
  final bool Function(T) canTravel;

  /// Locate a marker or fall back to the last known exterior.
  T? locate(bool Function(T) matches, {T? fallback}) => spots.where(matches).firstOrNull ?? fallback;

  /// Advance with wrapping.
  T cycle(T current, int delta) => spots[(spots.indexOf(current) + delta) % spots.length];

  /// Prefer forward movement with a penalty for lateral distance.
  T move(T current, Facing direction) {
    T best = current;
    double score = double.infinity;
    for (final T candidate in spots) {
      final Point<double> v = center(candidate) - center(current);
      final double along = v.x * direction.x + v.y * direction.y;
      if (along <= 0) {
        continue;
      }
      final double across = (v.x * direction.y - v.y * direction.x).abs();
      final double distance = along + across * 1.35 + across * across / along;
      if (distance < score) {
        score = distance;
        best = candidate;
      }
    }
    return best;
  }

  /// Hit testing prioritises bounds before distance to the marker.
  T? pointAt(Point<double> point, {double padding = .3, double radius = 1.65}) {
    T? best;
    double score = double.infinity;
    bool inside = false;
    for (final T place in spots) {
      final Rectangle<num> r = bounds(place);
      final bool near = point.x >= r.left - padding && point.y >= r.top - padding && point.x < r.right + padding && point.y < r.bottom + padding;
      final double distance = center(place).distanceTo(point);
      if (!near && (inside || distance > radius)) {
        continue;
      }
      if (near && !inside || distance < score) {
        best = place;
        score = distance;
        inside = near;
      }
    }
    return best;
  }
}

/// Flag-backed markers keep their identity across map edits and saves.
class MapMarkers {
  /// The namespace belongs to the calling game.
  const MapMarkers(this.flags, {this.prefix = 'pin', required this.count});

  /// Persistent storage shared with discovery flags.
  final Set<String> flags;

  /// Stable namespace for saved markers.
  final String prefix;

  /// Number of supported symbols.
  final int count;

  /// Read a marker, ignoring unknown symbol indices.
  int? operator [](Object place) {
    final String key = '$prefix:$place:';
    final String? stored = flags.where((s) => s.startsWith(key)).firstOrNull;
    final int? index = stored == null ? null : int.tryParse(stored.substring(key.length));
    return index != null && index >= 0 && index < count ? index : null;
  }

  /// A null marker erases the pin.
  void operator []=(Object place, int? symbol) {
    if (symbol != null && (symbol < 0 || symbol >= count)) {
      throw RangeError.value(symbol);
    }
    final String key = '$prefix:$place:';
    flags.removeWhere((s) => s.startsWith(key));
    if (symbol != null) {
      flags.add('$key$symbol');
    }
  }
}
