import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:libremon/src/audio/playback_queue.dart';

/// The player behind a [MusicDirector]: audioplayers, just_audio, a native
/// channel… Tracks loop until replaced.
abstract interface class MusicOutput<T> {
  /// Loads [track], replacing [previous]. Do not start playing yet.
  Future<void> load(T track, T? previous);

  /// Pauses playback, for example when the app goes to the background.
  Future<void> pause();

  /// Resumes playback after [pause].
  Future<void> resume();

  /// Releases the player.
  Future<void> dispose();
}

/// Plays the track chosen by [select] whenever the game state changes.
///
/// Call [sync] after any change that may alter the track. Music pauses
/// when it is disabled or the window loses focus, and resumes the same
/// track at the same position. Operations are serialised: a focus change
/// during loading never starts a stale track.
class MusicDirector<T extends Object> {
  /// Plays the tracks chosen by `select` through [output].
  MusicDirector(
    this.output, {
    required this.select,
    this.mood,
    Future<void> Function()? prepare,
    void Function(T? track, Object error)? onError,
  }) {
    _queue = PlaybackQueue<T>(
      load: output.load,
      prepare: prepare,
      pause: output.pause,
      resume: output.resume,
      release: output.dispose,
      mix: mood == null ? null : (track, value) => mood!(track, value),
      onError: onError ?? (track, error) => debugPrint('Music unavailable ($track): $error'),
    );
  }

  /// The player that makes the sound.
  final MusicOutput<T> output;

  /// Track already loaded, including a track paused by focus loss.
  T? get loaded => _queue.loaded;

  /// Track requested while decoding or fading the current track.
  T? get wanted => _queue.wanted;

  /// Whether the playback queue has been disposed.
  bool get closed => _queue.closed;

  /// The track the game wants now, or null for silence.
  final T? Function() select;

  /// Optional layered mixing, for example to raise the drums when a
  /// battle turns tense.
  final Future<void> Function(T track, int mood)? mood;

  late final PlaybackQueue<T> _queue;
  bool _enabled = true;
  bool _active = true;
  int _mood = 0;
  AppLifecycleListener? _lifecycle;

  /// Whether music plays. Turning it off pauses the current track.
  bool get enabled => _enabled;
  set enabled(bool value) {
    _enabled = value;
    sync();
  }

  /// False while the window is in the background.
  bool get active => _active;
  set active(bool value) {
    _active = value;
    sync();
  }

  /// Completes once the latest change has been applied.
  Future<void> get settled => _queue.settled;

  /// Plays the track `select` gives now, with [mood] for the mix.
  void sync({int? mood}) {
    if (_queue.closed) {
      return;
    }
    if (mood != null) {
      _mood = mood;
    }
    _queue.select(_enabled && _active ? select() : null, mood: _mood);
  }

  /// Pauses the music while the application is not in the foreground.
  void followLifecycle() {
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) => active = state == AppLifecycleState.resumed,
    );
  }

  /// Stops the music and releases the player.
  Future<void> dispose() {
    _lifecycle?.dispose();
    _lifecycle = null;
    return _queue.dispose();
  }
}
