import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:libremon/src/time/ambience.dart';

/// Where settings are kept between sessions. Wrap shared_preferences, a
/// file or the browser's local storage.
abstract interface class SettingsStore {
  /// The value saved for [key], if any.
  String? read(String key);

  /// Saves [value] for [key].
  void write(String key, String value);
}

/// A [SettingsStore] in memory, for tests and previews.
class MemorySettingsStore implements SettingsStore {
  /// The values, by key.
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String value) => values[key] = value;
}

/// The player's preferences: audio, language, text speed and the visual
/// settings of [ambience].
///
/// Every change notifies listeners and is written to [store] at once. Read
/// errors fall back to the defaults, so a corrupted value never prevents
/// the game from starting. Add your own entries with [extra].
class GameSettings extends ChangeNotifier {
  /// Settings kept in [store] under [key], applied to [ambience].
  GameSettings(this.store, this.ambience, {this.key = 'settings', this.language = 'en'}) {
    _load();
  }

  /// Where the settings are kept.
  final SettingsStore store;

  /// The visual settings they apply to.
  final Ambience ambience;

  /// The key of the settings in [store].
  final String key;

  /// The language tag of the game.
  String language;

  /// Whether music plays.
  bool music = true;

  /// Whether sound effects play.
  bool soundEffects = true;

  /// Music volume, from 0 to 1.
  double musicVolume = 1;

  /// Sound effects volume, from 0 to 1.
  double effectsVolume = 1;

  /// Game-specific settings, kept as JSON values.
  final extra = <String, Object?>{};

  /// Changes some settings, then saves once.
  void update(void Function(GameSettings settings) change) {
    change(this);
    _save();
    notifyListeners();
  }

  /// Turns a visual [effect] on or off, and saves.
  void toggle(VisualEffect effect, bool enabled) => update((s) {
    if (enabled) {
      ambience.effects.add(effect);
    } else {
      ambience.effects.remove(effect);
    }
  });

  /// The settings, as saved.
  Map<String, Object?> toJson() => {
    'language': language,
    'music': music,
    'soundEffects': soundEffects,
    'musicVolume': musicVolume,
    'effectsVolume': effectsVolume,
    'speed': ambience.speed.name,
    'effects': ambience.effects.map((e) => e.name).toList(),
    'exposure': ambience.exposure,
    'contrast': ambience.contrast,
    'renderScale': ambience.renderScale,
    'autoRenderScale': ambience.autoRenderScale,
    'extra': extra,
  };

  void _save() => store.write(key, jsonEncode(toJson()));

  /// Reapply stored preferences after importing a game snapshot.
  void reload() {
    _load();
    notifyListeners();
  }

  void _load() {
    final String? raw = store.read(key);
    if (raw == null) {
      return;
    }
    try {
      final data = jsonDecode(raw) as Map;
      T read<T>(String name, T fallback) => data[name] is T ? data[name] as T : fallback;
      language = read('language', language);
      music = read('music', music);
      soundEffects = read('soundEffects', soundEffects);
      musicVolume = read<num>('musicVolume', musicVolume).toDouble().clamp(0, 1);
      effectsVolume = read<num>('effectsVolume', effectsVolume).toDouble().clamp(0, 1);
      ambience.speed = TextSpeed.values.asNameMap()[data['speed']] ?? ambience.speed;
      if (data['effects'] case final List<Object?> names) {
        final Map<String, VisualEffect> known = VisualEffect.values.asNameMap();
        ambience.effects
          ..clear()
          ..addAll([for (final n in names) ?known[n]]);
      }
      ambience.exposure = read<num>('exposure', ambience.exposure).toDouble().clamp(.5, 1.5);
      ambience.autoRenderScale = read<bool>('autoRenderScale', false);
      ambience.renderScale = read<num>('renderScale', ambience.renderScale).toDouble().clamp(.5, 1);
      ambience.contrast = read<num>('contrast', ambience.contrast).toDouble().clamp(.5, 1.5);
      if (data['extra'] case final Map<Object?, Object?> values) {
        extra.addAll(Map<String, Object?>.from(values));
      }
    } on Object catch (error) {
      debugPrint('Ignoring invalid settings: $error');
    }
  }
}
