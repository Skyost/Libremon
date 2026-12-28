import 'dart:math';

import 'package:libremon/src/time/game_clock.dart';

/// The weather of outdoor maps.
enum Weather {
  /// No weather.
  clear,

  /// Mist over the landscape.
  mist,

  /// Rain, which leaves the ground wet for a while.
  rain,

  /// Snow, which frosts the grass.
  snow,

  /// Falling leaves.
  autumn,
}

/// Optional rendering features. A game can expose them as settings.
enum VisualEffect {
  /// Glow around bright lights.
  bloom,

  /// Depth of field.
  depth,

  /// Colour grading.
  grade,

  /// Darker corners.
  vignette,

  /// Soft diffuse light.
  diffuse,

  /// Contact and cast shadows.
  shadows,

  /// Sun shafts and light rays.
  rays,

  /// Relief from normal maps.
  normals,

  /// Wind in grass and trees.
  wind,

  /// Ambient particles.
  particles,

  /// Morning fog and mist.
  fog,

  /// Dust in the air.
  dust,

  /// Fireflies at night.
  fireflies,

  /// Falling leaves.
  leaves,

  /// Reflections on water.
  reflection,

  /// Screen distortion around strikes.
  distortion,
}

/// Characters revealed per second. Zero shows each page at once.
enum TextSpeed {
  /// Slow.
  slow(20),

  /// Medium.
  medium(36),

  /// Fast.
  fast(65),

  /// Whole pages at once.
  instant(0);

  const TextSpeed(this.rate);

  /// Letters per second, 0 for a whole page at once.
  final int rate;
}

/// World time with the weather and the visual settings derived from it.
class Ambience extends WorldTime {
  /// The world time, with weather and visual settings.
  Ambience({super.secondsPerHour});

  /// The weather.
  Weather weather = Weather.clear;

  /// The text speed.
  TextSpeed speed = TextSpeed.medium;

  /// Brightness, around 1.
  double exposure = 1;

  /// Contrast, around 1.
  double contrast = 1;

  /// Adapt lighting to raster timings, keeping the manual setting intact.
  bool autoRenderScale = false;

  double _renderScale = 1;

  /// Scale of the final lighting pass, relative to physical pixels.
  /// The field defaults to full resolution. UI remains at native density.
  double get renderScale => _renderScale;
  set renderScale(double value) {
    if (!value.isFinite || value < .5 || value > 1) {
      throw ArgumentError.value(value, 'renderScale', 'Expected a scale between 0.5 and 1');
    }
    _renderScale = value;
  }

  /// The visual effects turned on.
  final Set<VisualEffect> effects = VisualEffect.values.toSet();

  /// Whether [e] is turned on.
  bool has(VisualEffect e) => effects.contains(e);

  /// Height of the sun, from -1 at midnight to 1 at noon.
  double get sun => sin((hour - 6) * pi / 12);

  /// Daylight, from 0 at night to 1 by day.
  double get day => ((sun + .24) * 2.1).clamp(0, 1);

  /// How close to sunrise or sunset it is, from 0 to 1.
  double get twilight => max(0, 1 - (sun - .08).abs() * 2.6);

  /// The settings, for a save.
  Map<String, Object?> toJson() => {
    'hour': hour,
    'cycle': cycle,
    'weather': weather.name,
    'speed': speed.name,
    'effects': effects.map((e) => e.name).toList(),
    'exposure': exposure,
    'contrast': contrast,
    if (autoRenderScale) 'autoRenderScale': true,
    if (renderScale != 1) 'renderScale': renderScale,
  };

  /// Restores settings saved with [toJson].
  void restore(Map<Object?, Object?> data) {
    hour = (data['hour'] as num).toDouble();
    cycle = data['cycle'] as bool;
    weather = Weather.values.byName(data['weather'] as String);
    speed = TextSpeed.values.byName(data['speed'] as String);
    effects
      ..clear()
      ..addAll((data['effects'] as List).map((s) => VisualEffect.values.byName(s as String)));
    exposure = (data['exposure'] as num).toDouble();
    contrast = (data['contrast'] as num).toDouble();
    autoRenderScale = data['autoRenderScale'] == true;
    renderScale = switch (data['renderScale']) {
      final num v when v >= .5 && v <= 1 => v.toDouble(),
      _ => 1,
    };
  }
}
