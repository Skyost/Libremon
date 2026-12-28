import 'dart:math';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:libremon/src/effects/effect_shaders.dart';
import 'package:libremon/src/effects/element_style.dart';
import 'package:libremon/src/rendering/light.dart';
import 'package:libremon/src/rendering/lighting_output.dart';
import 'package:libremon/src/rendering/surface_maps.dart';
import 'package:libremon/src/rendering/uniforms.dart';
import 'package:libremon/src/time/ambience.dart';

/// Asset key of the lighting shader shipped with libremon.
const lightingShader = 'packages/libremon/shaders/post_processing/lighting.frag';

/// Ambient effects tied to a kind of place.
enum Biome {
  /// Open country, with no particular ambience.
  plain,

  /// Dappled shade from the canopy.
  forest,

  /// Floating golden motes and shafts of light.
  goldenDust,

  /// Falling ash and flickering embers.
  embers,

  /// Foam on the water.
  coast,

  /// Glints on ice.
  frost,

  /// Glowing inlays on stone, and a faint shimmer.
  ruins,

  /// Snow on the ground.
  alpine,
}

/// The field post-process: day and night, up to ten point lights, cloud
/// shadows, materials, relief, contact shadows, depth of field, mist, sun
/// shafts, bloom, colour grading, vignette, a fade to black towards
/// [focus], and screen distortion around an [impact].
///
/// Only [lights] is required. The other layers are optional: register them
/// while the scene renders, in screen coordinates.
/// - [depth] protects sprites from blur and distortion, and places them in
///   depth for the depth of field.
/// - [ground] gives a normal map for the relief of the terrain.
/// - [maps] receives materials, contact shadows and bloom sources.
class LightingPass {
  /// A post-process lit according to [ambience].
  LightingPass(this.ambience, {this.effects, this.indoorDaylight = .84});

  /// Time of day, weather and visual settings.
  final Ambience ambience;

  /// Needed for the bloom.
  final EffectShaders? effects;

  /// Light level indoors. A room with windows can set [roomDay] instead.
  double indoorDaylight;

  /// Light level of the current room, overriding [indoorDaylight].
  double? roomDay;

  /// The point lights of this frame.
  final lights = <Light>[];

  /// Where the fade to black closes, in screen pixels.
  Offset focus = Offset.zero;

  /// Whether the scene is outdoors and follows the sun.
  bool outside = true;

  /// 0 shows the scene, 1 hides it completely.
  double fade = 0;

  /// A heat haze over the distant scenery, from 0 to 1.
  double heat = 0;

  /// Extra mist, added to the morning fog.
  double mist = 0;

  /// The landscape, which tints mist, sky and grading.
  Biome biome = Biome.plain;

  /// Screen position of the world origin and size of one world pixel, so
  /// clouds, mist and materials stay attached to the ground.
  Offset worldOrigin = Offset.zero;

  /// Screen size of one world pixel.
  Offset projection = const Offset(1, 1);

  /// Screen position of the latest strike. The distortion is visible while
  /// [impactStrength] is above 0, typically `sin(progress * pi)`.
  Offset impact = Offset.zero;

  /// Strength of the distortion around [impact].
  double impactStrength = 0;

  /// The shape of the distortion.
  EnergyMotif impactMotif = EnergyMotif.burst;

  /// Materials, contact shadows and bloom sources of this frame.
  late SurfaceMaps maps;
  final _depth = DepthMask();
  final _output = LightingOutput();
  final _adaptive = AdaptiveResolution();
  bool _listening = false;

  /// The current display scale. The saved manual value never tracks timings.
  double get lightingScale => ambience.autoRenderScale ? _adaptive.scale : ambience.renderScale;

  void _listen(bool enabled) {
    if (enabled == _listening) {
      return;
    }
    _listening = enabled;
    if (enabled) {
      SchedulerBinding.instance.addTimingsCallback(_timings);
    } else {
      SchedulerBinding.instance.removeTimingsCallback(_timings);
    }
  }

  void _timings(List<FrameTiming> frames) {
    if (!_listening) {
      return;
    }
    for (final frame in frames) {
      _adaptive.sample(frame.rasterDuration);
    }
  }

  final _rectInk = Paint();

  /// Reuse a still frame underneath a menu. Set back to false when play resumes.
  bool frozen = false;

  /// Refresh a frozen frame after a scene or settings change.
  void invalidate() => _output.clear();

  /// Releases the cached frame, mask and shader after loading.
  void dispose() {
    _listen(false);
    _output.clear();
    _depth.dispose();
    _program?.dispose();
    _program = null;
  }

  final _ground = <(Image, Rect, Rect)>[];
  double _clock = 0;
  double? _rainAt;
  FragmentShader? _program;
  FragmentShader get _shader => _program!;

  /// Seconds since the pass started.
  double get clock => _clock;

  /// Load the shader before the first frame.
  Future<void> onLoad() async {
    _program = (await FragmentProgram.fromAsset(lightingShader)).fragmentShader();
  }

  /// Advance shader time unless the last frame is frozen.
  void update(double dt) {
    if (!frozen) {
      _clock += dt;
    }
  }

  /// Ground stays wet for 32 seconds after the rain stops.
  double wetness([Ambience? environment, double? time]) {
    final double now = time ?? frameTime;
    if ((environment ?? frameAmbience).weather == Weather.rain) {
      _rainAt = now;
    }
    return _rainAt == null ? 0 : (1 - (now - _rainAt!) / 32).clamp(0, 1);
  }

  /// Override for a photo or replay with its own lighting and clock.
  Ambience get frameAmbience => ambience;

  /// Shader time, independent of the time of day.
  double get frameTime => clock;

  /// Canvas for custom depth stamps and foreground cutouts.
  Canvas get mask => _depth.canvas;

  /// Recorder used by scene inspection tools.
  PictureRecorder get recorder => _depth.recorder;

  /// Encodes the contact height and protection of a custom stamp.
  Color depthColor(double contact, {bool sharp = false, double opacity = 1}) => _depth.tint(contact, sharp: sharp, opacity: opacity);

  /// Reset the temporary layers before drawing a scene.
  void start(Size size) {
    final Ambience e = frameAmbience;
    maps = SurfaceMaps(
      size,
      bloom: e.has(VisualEffect.bloom),
      shadows: e.has(VisualEffect.shadows),
    );
    _ground.clear();
    _depth.start();
  }

  /// A normal map for the terrain drawn at [dst].
  void ground(Image image, Rect dst, {Rect? src}) => _ground.add((image, src ?? Rect.fromLTWH(0, 0, image.width * 1.0, image.height * 1.0), dst));

  /// Registers a sprite drawn at [dest]. [contact] is the screen height of
  /// its ground contact, from 0 (top) to 1 (bottom). [sharp] keeps it in
  /// focus and protects it from distortion, as for characters.
  void depth(
    Image image,
    Rect src,
    Rect dest,
    double contact, {
    bool sharp = false,
    double opacity = 1,
  }) {
    _depth.sprite(image, src, dest, _depth.tint(contact, sharp: sharp, opacity: opacity));
  }

  /// Like [depth], for a shape drawn without an image.
  void depthRect(Rect dest, double contact, {bool sharp = false}) => _depth.canvas.drawRect(dest, _rectInk..color = _depth.tint(contact, sharp: sharp));

  /// Merge projected terrain normals. The caller owns a merged image
  /// only when more than one terrain was registered.
  (Image?, Rect) groundNormals(Size size) {
    if (_ground.isEmpty) {
      return (null, Rect.zero);
    }
    if (_ground.length == 1) {
      return (_ground.single.$1, _ground.single.$3);
    }
    final rec = PictureRecorder();
    final surface = Canvas(rec);
    final ink = Paint()..isAntiAlias = false;
    for (final (image, src, dst) in _ground) {
      surface.drawImageRect(image, src, dst, ink);
    }
    final Picture picture = rec.endRecording();
    final Image image = picture.toImageSync(size.width.ceil(), size.height.ceil());
    picture.dispose();
    return (image, Rect.fromLTWH(0, 0, image.width * 1.0, image.height * 1.0));
  }

  /// Physical pixels per logical pixel in the current view.
  double pixelRatio = 1;

  /// Share the display density and adaptive resolution with renderers
  /// that do their own lighting and bypass the post-processing pass.
  void configureView(double pixelRatio) {
    if (!pixelRatio.isFinite || pixelRatio <= 0) {
      throw ArgumentError.value(pixelRatio, 'pixelRatio');
    }
    this.pixelRatio = pixelRatio;
    _listen(ambience.autoRenderScale && !frozen);
  }

  /// Paint a scene in logical pixels before applying its lighting. The callback
  /// records depth and lights in the same pass and can be skipped while frozen.
  void render(Canvas canvas, Size size, void Function(Canvas) draw, {required double pixelRatio}) {
    if (size.width < 1 || size.height < 1) {
      return;
    }
    configureView(pixelRatio);
    _output.render(
      canvas,
      size,
      pixelRatio: pixelRatio,
      scale: lightingScale,
      frozen: frozen,
      paint: (target, ink) => _paint(size, target, ink, draw),
    );
  }

  void _paint(Size area, Canvas canvas, Paint ink, void Function(Canvas) draw) {
    start(area);
    final Image source = _rasterize(area, draw);
    final Image depthMap = _depth.finish(area);
    final Ambience e = frameAmbience;
    final double moment = frameTime;
    final double fog = !outside || !e.has(VisualEffect.fog)
        ? 0.0
        : e.weather == Weather.mist
        ? 1.0
        : max(0.0, 1.0 - (e.hour - 6).abs() / 2) * .6;
    final List<Light> visible = visibleLights(lights, area, focus);
    final (Image? normal, Rect terrain) = e.has(VisualEffect.normals) ? groundNormals(area) : (null, Rect.zero);
    _emitLights(visible, area.height, moment);
    final Image? materials = maps.finishMaterials(
      needed: maps.shadows || e.has(VisualEffect.reflection) || biome.index > 1 || (e.has(VisualEffect.fog) && max(mist, fog) > 0),
    );
    final Image? glow = maps.finishBloom(effects);
    _bindFrame(e, area, moment, terrain, fog, visible, glow != null, materials != null);
    _shader
      ..setImageSampler(0, source)
      ..setImageSampler(1, depthMap)
      ..setImageSampler(2, normal ?? depthMap)
      ..setImageSampler(3, materials ?? depthMap)
      ..setImageSampler(4, glow ?? depthMap, filterQuality: FilterQuality.low);
    canvas.drawRect(Offset.zero & area, ink..shader = _shader);
    if (_ground.length > 1) {
      normal?.dispose();
    }
    materials?.dispose();
    glow?.dispose();
    source.dispose();
    depthMap.dispose();
    finishFrame();
  }

  void _emitLights(List<Light> visible, double height, double moment) {
    for (final l in visible) {
      if (l.power * l.emission < .065) {
        continue;
      }
      final double r = min(height * .037, l.radius * .133);
      maps.emit(
        Rect.fromCircle(center: l.at, radius: r),
        l.color,
        l.intensity(moment) * l.emission,
        ellipse: true,
      );
    }
  }

  void _bindFrame(Ambience e, Size area, double moment, Rect terrain, double fog, List<Light> visible, bool bloom, bool materials) {
    double enabled(VisualEffect fx) => e.has(fx) ? 1 : 0;
    final double daylight = outside ? e.day : roomDay ?? indoorDaylight;
    final double twilight = outside ? e.twilight : (roomDay == null ? 0.0 : .3 * e.twilight);
    final bool cloudy = outside && (e.weather == Weather.rain || e.weather == Weather.snow);
    final double damp = wetness();
    final u = Uniforms(_shader);
    u
      ..setSize(area)
      ..setOffset(focus)
      ..setFloats([
        moment,
        daylight,
        twilight,
        if (cloudy) 1 else 0,
        enabled(VisualEffect.depth),
        enabled(VisualEffect.vignette),
        e.exposure,
        e.contrast,
        max(fog, mist),
        enabled(VisualEffect.rays),
        enabled(VisualEffect.diffuse),
        enabled(VisualEffect.grade),
        if (bloom) 1 else 0,
        enabled(VisualEffect.normals),
        if (outside) 1 else 0,
        cos(e.hour * pi / 12 - pi / 2),
        impact.dx,
        impact.dy,
        max(0, impactStrength),
        enabled(VisualEffect.distortion),
      ]);
    for (var i = 0; i < 10; i++) {
      if (i >= visible.length) {
        u.setFloats(const [0, 0, 1, 0, 0, 0, 0, 0]);
        continue;
      }
      final Light l = visible[i];
      u
        ..setOffset(l.at)
        ..setFloats([
          l.radius,
          max(0, l.intensity(moment)),
          l.color.r,
          l.color.g,
          l.color.b,
          l.emission,
        ]);
    }
    u
      ..setFloats([terrain.left, terrain.top, terrain.width, terrain.height, fade, heat])
      ..setOffset(worldOrigin)
      ..setOffset(projection)
      ..setFloats([
        biome.index.toDouble(),
        if (outside) damp else 0,
        if (materials) 1 else 0,
        enabled(VisualEffect.shadows),
        impactMotif.index.toDouble(),
        enabled(VisualEffect.reflection),
        enabled(VisualEffect.fog),
        enabled(VisualEffect.particles),
        if (e.weather == Weather.rain && outside) 1 else 0,
        enabled(VisualEffect.wind),
        enabled(VisualEffect.dust),
        enabled(VisualEffect.rays),
      ]);
  }

  /// Games with a debug overlay may keep these until the next [start].
  void finishFrame() => lights.clear();

  Image _rasterize(Size size, void Function(Canvas) draw) {
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder)..scale(pixelRatio);
    draw(canvas);
    final Picture picture = recorder.endRecording();
    try {
      return picture.toImageSync((size.width * pixelRatio).ceil(), (size.height * pixelRatio).ceil());
    } finally {
      picture.dispose();
    }
  }
}
