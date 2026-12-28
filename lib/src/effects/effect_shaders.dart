import 'dart:math';
import 'dart:ui';

import 'package:libremon/src/effects/element_style.dart';
import 'package:libremon/src/field/grid.dart';
import 'package:libremon/src/rendering/shader_passes.dart';

/// The fragment shaders shipped with Libremon.
enum EffectPass {
  /// Reflections of sprites on water.
  reflection('environment/reflections'),

  /// A sheet of wind poses for a tree sprite. See [CanopyAtlas].
  canopy('environment/vegetation'),

  /// Tufts of tall grass that bend in the wind and around an actor.
  grass('environment/grass'),

  /// A falling sheet of water with crest, foam and spray.
  waterfall('environment/cascade'),

  /// Animated water with ripples, whirlpools, splashes and rain.
  water('environment/water'),

  /// Cracks, glints and highlights over an ice texture.
  ice('environment/ice'),

  /// Clouds, glints and rain streaks on a window pane.
  glass('environment/glass'),

  /// A plume of smoke or steam.
  smoke('atmosphere/smoke'),

  /// Falling rain with splashes, or snow with wind gusts.
  precipitation('atmosphere/precipitation'),

  /// An elemental strike. See [EnergyMotif].
  energy('battle/energy'),

  /// A sprite that crumbles into grains.
  dissolve('battle/dissolve'),

  /// Screen transitions and glowing rings. See [TransitionMode].
  transition('battle/transition'),

  /// A 13-tap blur for glows.
  bloom('post_processing/bloom');

  const EffectPass(this.path);

  /// The shader file, without its extension.
  final String path;

  /// The asset key of the shader.
  String get asset => 'packages/libremon/shaders/$path.frag';
}

/// Full-screen transitions.
enum TransitionMode {
  /// Alternating rows that cover the screen, typically before a battle.
  wipe,

  /// A ring closing on its centre, typically around a capture.
  ring,

  /// A pulsing halo, typically around a transformation.
  halo,

  /// A halo with many rays, typically around a rare appearance.
  radiant,
}

/// Typed access to the Libremon shaders. Load once, then draw any number
/// of effects per frame. All rectangles are in canvas coordinates.
class EffectShaders {
  /// The helpers for [passes], all by default. Call [load] first.
  EffectShaders({Iterable<EffectPass> passes = EffectPass.values})
    : _passes = ShaderPasses({for (final pass in passes) pass: pass.asset})..smooth.addAll(const [EffectPass.bloom, EffectPass.reflection]);

  final ShaderPasses<EffectPass> _passes;

  /// Loads the shaders.
  Future<void> load() => _passes.load();

  /// Draws [pass] with raw uniform [data], for effects without a helper.
  void draw(
    Canvas canvas,
    EffectPass pass,
    Rect rect,
    List<double> data, {
    Image? image,
    Rect? bounds,
  }) => _passes.draw(canvas, pass, rect, data, image: image, bounds: bounds);

  /// Rain, or snow when [snow] is true. [wind] leans the snow, and a
  /// value below -1 adds a dense blizzard layer. [gust] shifts the flakes.
  /// [anchor] is the world offset of the view, so splashes stay on the
  /// ground while the camera moves.
  void precipitation(
    Canvas canvas,
    Rect rect, {
    required double time,
    bool snow = false,
    double wind = .18,
    double gust = 0,
    Offset anchor = Offset.zero,
  }) => draw(canvas, EffectPass.precipitation, rect, [
    time,
    if (snow) 1 else 0,
    wind,
    gust,
    anchor.dx,
    anchor.dy,
  ]);

  /// A plume rising from the bottom centre of [rect].
  void smoke(
    Canvas canvas,
    Rect rect, {
    required double time,
    double drift = .16,
    double opacity = .58,
    bool cold = false,
  }) => draw(canvas, EffectPass.smoke, rect, [time, drift, opacity, if (cold) 1 else 0]);

  /// An elemental strike centred on [at]. [progress] runs from 0 to 1.
  /// The intensity follows `sin(progress * pi)` unless given.
  void energy(
    Canvas canvas,
    Offset at,
    double radius,
    ElementStyle style, {
    required double progress,
    required double time,
    double? intensity,
    bool particles = true,
  }) {
    final Color c = style.color;
    draw(canvas, EffectPass.energy, Rect.fromCircle(center: at, radius: radius), [
      style.motif.index.toDouble(),
      progress,
      intensity ?? sin(progress.clamp(0, 1) * pi),
      if (particles) 1 else 0,
      c.r,
      c.g,
      c.b,
      time,
    ]);
  }

  /// A full-screen transition over [rect], [progress] from 0 to 1.
  void transition(
    Canvas canvas,
    Rect rect,
    TransitionMode mode, {
    required double progress,
    required double time,
    double intensity = 1,
    Color color = const Color(0xffffffff),
  }) {
    if (intensity <= 0) {
      return;
    }
    draw(canvas, EffectPass.transition, rect, [
      mode.index.toDouble(),
      progress,
      time,
      intensity,
      color.r,
      color.g,
      color.b,
      color.a,
    ]);
  }

  /// Draws the [src] part of [image] into [dst], crumbling away as
  /// [amount] goes from 0 to 1. [tint] blends the sprite towards [color].
  void dissolve(
    Canvas canvas,
    Image image,
    Rect src,
    Rect dst, {
    required double amount,
    double tint = 0,
    Color color = const Color(0xffffffff),
    double alpha = 1,
    double phase = 0,
  }) => draw(canvas, EffectPass.dissolve, dst, [
    src.left,
    src.top,
    src.width,
    src.height,
    amount,
    tint,
    alpha,
    phase,
    color.r,
    color.g,
    color.b,
    color.a,
  ], image: image);

  /// Tall grass over one tile drawn at [rect]. [origin] is the tile
  /// position and [actor] the feet of the closest character, both in map
  /// pixels. Pass the world dimensions of one tile as [cellSize], before zoom.
  /// With [foreground], only the blades in front of the actor are
  /// drawn, to cover their feet. [frost] turns the grass alpine.
  void grass(
    Canvas canvas,
    Rect rect, {
    required Offset origin,
    required Offset actor,
    required double time,
    double wind = 1,
    bool foreground = false,
    double frost = 0,
    Size cellSize = const Size.square(defaultTileSize * 1.0),
  }) {
    // The shader draws 32 logical samples per axis, regardless of projection.
    if (cellSize.isEmpty || !cellSize.isFinite) {
      return;
    }
    final double sx = 32 / cellSize.width;
    final double sy = 32 / cellSize.height;
    draw(canvas, EffectPass.grass, rect, [
      origin.dx * sx,
      origin.dy * sy,
      actor.dx * sx,
      actor.dy * sy,
      time,
      wind,
      if (foreground) 1 else 0,
      frost,
    ]);
  }

  /// A waterfall in [rect]. [world] is its position in map pixels and
  /// [height] its height in map pixels.
  void waterfall(
    Canvas canvas,
    Rect rect, {
    required Offset world,
    required double time,
    required double height,
    bool crest = true,
    bool foot = true,
    bool front = false,
    bool spray = true,
    Rect? bounds,
  }) => draw(canvas, EffectPass.waterfall, rect, [
    world.dx,
    world.dy,
    time,
    height,
    if (crest) 1 else 0,
    if (foot) 1 else 0,
    if (front) 1 else 0,
    if (spray) 1 else 0,
  ], bounds: bounds);

  /// Water in [rect]. [phaseOrigin] is the world position of the rect, so
  /// adjacent water surfaces join seamlessly.
  void water(
    Canvas canvas,
    Rect rect, {
    required double time,
    required Offset phaseOrigin,
    double daylight = 1,
    double rain = 0,
    Offset? vortex,
    double vortexRadius = 0,
    double vortexStrength = 1,
    Offset splash = Offset.zero,
    double splashAge = 1,
    double splashStrength = 0,
  }) => draw(canvas, EffectPass.water, rect, [
    vortex?.dx ?? 0,
    vortex?.dy ?? 0,
    if (vortex == null) 0 else vortexRadius,
    vortexStrength,
    time,
    daylight,
    rain,
    splash.dx,
    splash.dy,
    splashAge,
    splashStrength,
    phaseOrigin.dx,
    phaseOrigin.dy,
  ]);

  /// Reflects the [src] part of [sprite], standing at [rect], on water
  /// below it. [origin] and [projection] map screen pixels to world pixels.
  void reflection(
    Canvas canvas,
    Image sprite,
    Rect src,
    Rect rect, {
    required Offset origin,
    required Offset projection,
    required double time,
    double compression = .82,
    double maxHeight = 40,
    double distortion = 1,
    double visibility = 1,
    Rect? bounds,
  }) => draw(
    canvas,
    EffectPass.reflection,
    rect,
    [
      src.left,
      src.top,
      src.width,
      src.height,
      origin.dx,
      origin.dy,
      projection.dx,
      projection.dy,
      time,
      compression,
      maxHeight,
      distortion,
      visibility,
    ],
    image: sprite,
    bounds: bounds ?? Rect.fromLTWH(rect.left, rect.bottom, rect.width, maxHeight),
  );

  /// Highlights and cracks over the [ground] texture drawn at [rect].
  /// [origin] and [projection] map screen pixels to world pixels.
  void ice(
    Canvas canvas,
    Image ground,
    Rect rect, {
    required Offset origin,
    required Offset projection,
    required double time,
    double distortion = 1,
  }) => draw(canvas, EffectPass.ice, rect, [
    origin.dx,
    origin.dy,
    projection.dx,
    projection.dy,
    time,
    distortion,
  ], image: ground);

  /// A window pane at [rect]. [pane] is its size in art pixels.
  void glass(
    Canvas canvas,
    Rect rect, {
    required double time,
    required Size pane,
    double daylight = 1,
    double rain = 0,
    double reflections = 1,
  }) => draw(canvas, EffectPass.glass, rect, [
    time,
    daylight,
    rain,
    reflections,
    pane.width,
    pane.height,
  ]);

  /// Blurs [emission], drawn at quarter resolution, over [rect].
  void bloom(Canvas canvas, Image emission, Rect rect, {double stride = 1}) => draw(canvas, EffectPass.bloom, rect, [stride], image: emission);

  /// Releases the shaders.
  void dispose() => _passes.dispose();
}

/// Bakes the wind poses of tree sprites once, so the colour, shadow,
/// reflection and depth passes always share the same silhouette.
class CanopyAtlas {
  /// An atlas drawn with [effects].
  CanopyAtlas(this.effects);

  /// The shaders that bake the poses.
  final EffectShaders effects;
  final _sheets = <(Image, Rect, double), Image>{};
  static const _side = 5;
  static const _margin = 14.0;

  /// Returns the sheet, source and destination for [tree]'s [crop] drawn
  /// at [dst] and bent by [bend] screen pixels. [autumn] shifts the
  /// palette towards red and gold.
  (Image, Rect, Rect) pose(Image tree, Rect crop, Rect dst, double bend, {double autumn = 0}) {
    final CanopyProjection projection = project(tree, crop, dst, autumn: autumn);
    return (projection.sheet, projection.frame(bend), projection.bounds);
  }

  /// Resolve the atlas and projected bounds once for a fixed camera.
  CanopyProjection project(Image tree, Rect crop, Rect dst, {double autumn = 0}) {
    final double width = crop.width + 2 * _margin;
    final Image sheet = _sheets.putIfAbsent((tree, crop, autumn), () {
      final rec = PictureRecorder();
      final r = Rect.fromLTWH(0, 0, width * _side, crop.height * _side * 2);
      effects.draw(Canvas(rec), EffectPass.canopy, r, [
        crop.left,
        crop.top,
        crop.width,
        crop.height,
        _side.toDouble(),
        _side.toDouble(),
        _margin,
        autumn,
      ], image: tree);
      final Picture pic = rec.endRecording();
      final Image result = pic.toImageSync(r.width.ceil(), r.height.ceil());
      pic.dispose();
      return result;
    });
    final double pixel = dst.width / crop.width;
    return CanopyProjection._(
      sheet,
      Rect.fromLTWH(dst.left - _margin * pixel, dst.top, width * pixel, dst.height),
      pixel,
      width,
      crop.height,
    );
  }

  /// The baked shadow of the same pose, in the lower half of the sheet.
  Rect shadowSource(Rect poseSource) => poseSource.translate(0, poseSource.height * _side);

  /// Releases the baked sheets.
  void dispose() {
    for (final Image image in _sheets.values) {
      image.dispose();
    }
    _sheets.clear();
  }
}

/// Geometry shared by the wind, reflection, depth and shadow passes.
/// The sheet belongs to the [CanopyAtlas].
class CanopyProjection {
  CanopyProjection._(this.sheet, this.bounds, this._pixel, this._width, this._height);

  /// Both colour frames and shadow silhouettes.
  final Image sheet;

  /// Padded destination of the current tree.
  final Rect bounds;
  final double _pixel;
  final double _width;
  final double _height;
  int _last = -1;
  late Rect _frame;

  /// Reuse the crop while the bend stays within a single atlas frame.
  Rect frame(double bend) {
    const int side = CanopyAtlas._side;
    const int middle = side * side ~/ 2;
    final int index = middle + (bend / _pixel).round().clamp(-middle, middle);
    if (index != _last) {
      _last = index;
      _frame = Rect.fromLTWH(index % side * _width, index ~/ side * _height, _width, _height);
    }
    return _frame;
  }
}
