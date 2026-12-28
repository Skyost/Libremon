import 'dart:ui';

/// The visual signature of an energy strike. Each motif has its own
/// shape in the energy shader and its own screen distortion in
/// `LightingPass`.
enum EnergyMotif {
  /// An expanding ring with short rays. The default for any element.
  burst,

  /// Rising flames with a heat shimmer.
  flame,

  /// A crest that spreads outwards with a radial ripple.
  wave,

  /// Branching bolts.
  lightning,

  /// Concentric bands that twist the view.
  ripples,

  /// A drifting, wavering haze.
  haze,

  /// Six-armed crystals.
  frost,

  /// Gas and bubbles.
  bubbles,

  /// A cracking shock wave.
  quake,

  /// A swirling, shifting stream of colour.
  stream,
}

/// How an element looks on screen.
class ElementStyle {
  /// An element drawn in [color] with [motif].
  const ElementStyle(this.color, {this.motif = EnergyMotif.burst});

  /// The colour of its effects.
  final Color color;

  /// The shape of its strikes.
  final EnergyMotif motif;
}

/// Links the elements of a game to their visual styles. Elements without
/// a style use [fallback].
///
/// ```dart
/// const palette = ElementPalette<Element>({
///   Element.flare: ElementStyle(Color(0xffff7a2f), motif: EnergyMotif.flame),
///   Element.tide: ElementStyle(Color(0xff3aa0ff), motif: EnergyMotif.wave),
/// });
/// ```
class ElementPalette<T extends Object> {
  /// The [styles] of each element.
  const ElementPalette(this.styles, {this.fallback = const ElementStyle(Color(0xffffffff))});

  /// The style of each element.
  final Map<T, ElementStyle> styles;

  /// The style of elements not listed.
  final ElementStyle fallback;

  /// The style of [element].
  ElementStyle operator [](T element) => styles[element] ?? fallback;
}
