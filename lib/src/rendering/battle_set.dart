import 'dart:ui';

import 'package:libremon/src/rendering/backdrop.dart';

/// The scenery of one kind of battle: the planes behind the combatants,
/// back to front, and those in front of them, such as overhanging leaves.
///
/// [T] tags the ground and water, for example to pick footstep sounds or
/// splash effects, and stays free for the game to define.
class BattleSet<T> {
  /// A set with [behind] and [front] planes.
  const BattleSet({required this.behind, this.front = const [], this.floor, this.water, this.outdoors = true});

  /// Planes drawn before the combatants, back to front.
  final List<BackdropLayer> behind;

  /// Planes drawn over the combatants, back to front.
  final List<BackdropLayer> front;

  /// What the combatants stand on, or null over open water.
  final T? floor;

  /// The water in the scene, or null for none.
  final T? water;

  /// Whether daylight and weather reach the scene.
  final bool outdoors;

  /// Every plane in draw order, with [fighters] as a live plane between
  /// [behind] and [front].
  List<BackdropLayer> layers(void Function(Canvas canvas, Size size, double pan) fighters) => [
    ...behind,
    BackdropLayer.live('fighters', fighters),
    ...front,
  ];

  /// Draws the set with [backdrop], calling [fighters] in its place.
  /// Still planes are cached by [key], which should change with the set.
  void draw(
    Canvas canvas,
    Size size,
    ParallaxBackdrop backdrop, {
    required void Function(Canvas canvas, Size size, double pan) fighters,
    Object? key,
    double pan = 0,
  }) => backdrop.draw(canvas, size, layers(fighters), key: key, pan: pan);
}

/// Where combatants stand in a battle view, for any number per side.
///
/// Positions are fractions of the view: [near] is the foot of a lone
/// combatant on the player's side, nearer the viewer and larger, and [far]
/// that of a lone opponent. Partners spread [spacing] apart along the
/// width, the later ones slightly behind by [stagger] of the height.
class BattleFormation {
  /// A formation with the usual diagonal layout.
  const BattleFormation({
    this.near = const Offset(.27, .80),
    this.far = const Offset(.72, .52),
    this.nearPair,
    this.farPair,
    this.spacing = .17,
    this.stagger = .03,
    this.nearScale = 1,
    this.farScale = .78,
  });

  /// Foot of the player's lone combatant.
  final Offset near;

  /// Foot of the opponent's lone combatant.
  final Offset far;

  /// Optional offsets from [near] for two allies, in viewport fractions.
  final (Offset, Offset)? nearPair;

  /// Optional offsets from [far] for two opponents, in viewport fractions.
  final (Offset, Offset)? farPair;

  /// Horizontal distance between partners, as a share of the width.
  final double spacing;

  /// How much higher each odd slot stands, as a share of the height.
  final double stagger;

  /// Sprite scale on the player's side.
  final double nearScale;

  /// Sprite scale on the opponent's side.
  final double farScale;

  /// The foot of [slot] out of [count] on the player's side when [player]
  /// is true, in a view of [size].
  Offset foot(Size size, {required bool player, int slot = 0, int count = 1}) {
    if (count < 1 || slot < 0 || slot >= count) {
      throw RangeError.range(slot, 0, count - 1, 'slot');
    }
    final Offset base = player ? near : far;
    final (Offset, Offset)? pair = player ? nearPair : farPair;
    if (count == 2 && pair != null) {
      final Offset shift = slot == 0 ? pair.$1 : pair.$2;
      return Offset(base.dx * size.width + shift.dx * size.width, base.dy * size.height + shift.dy * size.height);
    }
    final double spread = (slot - (count - 1) / 2) * spacing;
    final double lift = slot.isOdd ? stagger : 0;
    return Offset((base.dx + spread) * size.width, (base.dy - lift) * size.height);
  }

  /// The sprite scale for a side, smaller for later slots that stand back.
  double scale({required bool player, int slot = 0}) => (player ? nearScale : farScale) * (slot.isOdd ? .94 : 1);

  /// Every foot in draw order, back to front: the opponents, then the
  /// player's side, each from the back row.
  List<({bool player, int slot, Offset foot})> order(Size size, {required int players, required int opponents}) => [
    for (final (bool side, int count) in [(false, opponents), (true, players)])
      for (final int slot in [for (var i = 0; i < count; i++) i]..sort((a, b) => (b.isOdd ? 1 : 0).compareTo(a.isOdd ? 1 : 0)))
        (player: side, slot: slot, foot: foot(size, player: side, slot: slot, count: count)),
  ];
}
