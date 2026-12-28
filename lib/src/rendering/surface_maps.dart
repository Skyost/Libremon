import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/effects/effect_shaders.dart';
import 'package:libremon/src/field/facing.dart';

/// How a surface reacts to light. The material map stores the kind in red
/// (index × 32) and the roughness in green. Blue holds contact shadows.
enum SurfaceKind {
  /// No particular material.
  neutral(255),

  /// Grass.
  grass(236),

  /// Stone and paving.
  stone(173),

  /// Wood.
  wood(112),

  /// Metal.
  metal(52),

  /// Roof tiles.
  roof(145),

  /// Water.
  water(31),

  /// Ice.
  ice(36),

  /// Earth and sand.
  earth(248);

  const SurfaceKind(this.roughness);

  /// Roughness, from 0 (glossy) to 255 (matte).
  final int roughness;

  /// The colour that encodes this material in a material map.
  Color get ink => Color.fromARGB(255, min(255, index * 32), roughness, 0);
}

Image _finish(PictureRecorder rec, Size size) {
  final Picture picture = rec.endRecording();
  final Image result = picture.toImageSync(size.width.ceil(), size.height.ceil());
  picture.dispose();
  return result;
}

/// Bakes the material map of a whole map, at four samples per tile. Draw it
/// each frame with [SurfaceMaps.terrain], at the same place as the map.
///
/// [lip] marks the lower edge of raised cells such as walls and ledges,
/// which then receive a contact shadow. [details] is replayed on top at
/// 1/8 scale, for contours the grid cannot express.
Image terrainProperties(
  int width,
  int height,
  SurfaceKind Function(Cell) kind, {
  bool Function(Cell)? lip,
  Picture? details,
}) {
  final rec = PictureRecorder();
  final c = Canvas(rec);
  final pen = Paint()..isAntiAlias = false;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final start = x;
      final SurfaceKind k = kind(Cell(x, y));
      while (x + 1 < width && kind(Cell(x + 1, y)) == k) {
        x++;
      }
      c.drawRect(Rect.fromLTWH(start * 4, y * 4, (x - start + 1) * 4, 4), pen..color = k.ink);
      if (lip == null) {
        continue;
      }
      for (var i = start; i <= x; i++) {
        if (lip(Cell(i, y)) && !lip(Cell(i, y + 1))) {
          c.drawRect(Rect.fromLTWH(i * 4, y * 4 + 3, 4, 1), pen..color = k.ink.withBlue(149));
        }
      }
    }
  }
  if (details != null) {
    c.scale(1 / 8);
    c.drawPicture(details);
  }
  return _finish(rec, Size(width * 4, height * 4));
}

/// The per-frame material and emission layers of [LightingPass]. Draw into
/// them in screen coordinates while rendering the scene.
class SurfaceMaps {
  /// Maps for a screen of [size], with or without [bloom] and [shadows].
  SurfaceMaps(this.size, {required this.bloom, required this.shadows});

  /// The size of the screen.
  final Size size;

  /// Whether bloom sources are recorded.
  final bool bloom;

  /// Whether contact shadows are recorded.
  final bool shadows;
  PictureRecorder? _materials;
  PictureRecorder? _emission;
  static final Map<SurfaceKind, Paint> _stampInks = {
    for (final kind in SurfaceKind.values)
      kind: Paint()
        ..filterQuality = FilterQuality.none
        ..colorFilter = ColorFilter.mode(kind.ink, BlendMode.srcIn),
  };
  static final _contact = Paint()
    ..blendMode = BlendMode.plus
    ..shader = Gradient.radial(Offset.zero, 1, const [Color(0xff0000ff), Color(0x000000ff)]);
  final _emissionInk = Paint()..blendMode = BlendMode.plus;

  /// The material map, at half resolution.
  late final Canvas materials = Canvas(_materials = PictureRecorder())..scale(.5);
  late final Canvas _glow = Canvas(_emission = PictureRecorder())..scale(.25);
  final _ink = Paint()
    ..isAntiAlias = false
    ..filterQuality = FilterQuality.none;

  /// Draws a baked [terrainProperties] image at [rect].
  void terrain(Image image, Rect rect) => materials.drawImageRect(
    image,
    Rect.fromLTWH(0, 0, image.width * 1.0, image.height * 1.0),
    rect,
    _ink,
  );

  /// Marks the opaque pixels of a sprite as [kind].
  void stamp(SurfaceKind kind, Image image, Rect src, Rect dst) => materials.drawImageRect(
    image,
    src,
    dst,
    _stampInks[kind]!,
  );

  /// A building: stone walls under a roof. The roof covers the top
  /// [roofShare] of the sprite, so rain streaks stop at the eaves.
  void stampFacade(Image image, Rect src, Rect dst, {double roofShare = .54}) {
    stamp(SurfaceKind.stone, image, src, dst);
    final double roof = src.height * roofShare;
    stamp(
      SurfaceKind.roof,
      image,
      Rect.fromLTWH(src.left, src.top, src.width, roof),
      Rect.fromLTWH(dst.left, dst.top, dst.width, dst.height * roofShare),
    );
  }

  /// A soft contact shadow under an object standing on [rect].
  void contact(Rect rect, [double power = 1]) {
    if (!shadows || rect.isEmpty || power <= 0) {
      return;
    }
    drawContact(materials, rect, power);
  }

  /// Records a contact in a retained group of static props.
  static void drawContact(Canvas c, Rect rect, [double power = 1]) {
    c.save();
    c.translate(rect.center.dx, rect.center.dy);
    c.scale(rect.width * .55, rect.height * .64);
    c.drawCircle(
      Offset.zero,
      1,
      power >= 1
          ? _contact
          : (Paint()
              ..blendMode = BlendMode.plus
              ..shader = Gradient.radial(Offset.zero, 1, [
                Color.fromRGBO(0, 0, 255, power.clamp(0, 1)),
                const Color(0x000000ff),
              ])),
    );
    c.restore();
  }

  /// A glowing source for the bloom, such as a window or a lamp.
  void emit(Rect rect, Color color, double strength, {bool ellipse = false}) {
    if (!bloom || strength <= .001 || rect.isEmpty || !(Offset.zero & size).overlaps(rect)) {
      return;
    }
    final Paint pen = _emissionInk..color = color.withValues(alpha: strength.clamp(0, 1));
    if (ellipse) {
      _glow.drawOval(rect, pen);
    } else {
      _glow.drawRect(rect, pen);
    }
  }

  /// The material map of this frame, or null once taken.
  /// Set [needed] to false when the shader has no material consumers.
  Image? finishMaterials({bool needed = true}) {
    final PictureRecorder? rec = _materials;
    if (rec == null || !rec.isRecording) {
      return null;
    }
    if (!needed) {
      rec.endRecording().dispose();
      return null;
    }
    return _finish(rec, size * .5);
  }

  /// Blurs only the authored sources, never the bright sky, white sprites
  /// or the interface.
  Image? finishBloom(EffectShaders? effects) {
    if (!(_emission?.isRecording ?? false)) {
      return null;
    }
    final reduced = Size((size.width / 4).ceilToDouble(), (size.height / 4).ceilToDouble());
    final Image source = _finish(_emission!, reduced);
    if (effects == null) {
      return source;
    }
    final rec = PictureRecorder();
    effects.bloom(
      Canvas(rec),
      source,
      Offset.zero & reduced,
      stride: max(1.35, size.shortestSide / 290),
    );
    final Image layer = _finish(rec, reduced);
    source.dispose();
    return layer;
  }
}
