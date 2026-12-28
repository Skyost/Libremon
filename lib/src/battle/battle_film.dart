import 'dart:convert';

/// A recording of a battle as a sequence of visible frames.
///
/// Unlike a [BattleJournal], a film never runs the rules again. Playing it
/// back draws, consumes no random number, awards no experience and runs
/// no script. It stays valid when the rules change, which makes it the
/// right format to keep and share memorable battles.
///
/// [S] is whatever the battle screen needs to draw one moment: the
/// combatants, their health, the message, the strike in progress.
class BattleFilm<S> {
  /// A film with [metadata], such as the sides, keeping up to [limit] frames.
  BattleFilm({this.metadata = const {}, this.limit = 400});

  /// Free information such as the place, the opponent and the date.
  final Map<String, Object?> metadata;

  /// The most frames a film may hold. Later frames are ignored.
  final int limit;

  /// The frames, in order.
  final frames = <S>[];

  /// Whether the player won.
  bool won = false;

  /// Whether the film holds [limit] frames.
  bool get full => frames.length >= limit;

  /// Records a frame. Returns false once the film is [full].
  bool record(S frame) {
    if (full) {
      return false;
    }
    frames.add(frame);
    return true;
  }

  /// The film, with each frame turned to JSON by [encode].
  Map<String, Object?> toJson(Object? Function(S frame) encode) => {
    'version': 1,
    'metadata': jsonDecode(jsonEncode(metadata)),
    'won': won,
    'frames': [for (final f in frames) encode(f)],
  };

  /// Reads a film. [decode] should throw a [FormatException] for an
  /// invalid frame: a corrupted film is rejected as a whole.
  static BattleFilm<S> fromJson<S>(Map<Object?, Object?> data, S Function(Object? json) decode, {int limit = 400}) {
    final Object? frames = data['frames'];
    if (data['version'] != 1 || frames is! List || data['metadata'] is! Map) {
      throw const FormatException('Unsupported battle film');
    }
    if (frames.isEmpty) {
      throw const FormatException('Empty battle film');
    }
    if (frames.length > limit) {
      throw const FormatException('Battle film too long');
    }
    final film = BattleFilm<S>(
      metadata: Map<String, Object?>.from(data['metadata'] as Map),
      limit: limit,
    )..won = data['won'] == true;
    for (final Object? f in frames) {
      film.frames.add(decode(f));
    }
    return film;
  }
}

/// Plays a [BattleFilm] back, one frame at a time.
class FilmPlayer<S> {
  /// Plays [film], showing each frame for [frameDuration] seconds.
  FilmPlayer(this.film, {this.frameDuration = 1.6});

  /// The film being played.
  final BattleFilm<S> film;

  /// Seconds per frame when playing on its own. Use [next] for a viewer
  /// that waits for the player.
  double frameDuration;

  /// The frame shown.
  int index = 0;
  double _elapsed = 0;

  /// Whether it advances on its own.
  bool playing = true;

  /// The frame shown.
  S get frame => film.frames[index];

  /// The frame before this one, to animate the change, such as a gauge
  /// draining.
  S? get previous => index == 0 ? null : film.frames[index - 1];

  /// Whether the last frame is shown.
  bool get finished => index == film.frames.length - 1;

  /// Seconds since the current frame appeared.
  double get age => _elapsed;

  /// Advances playback by [dt] seconds.
  void tick(double dt) {
    if (!playing) {
      return;
    }
    _elapsed += dt;
    if (_elapsed >= frameDuration && !finished) {
      next();
    }
  }

  /// Shows the next frame.
  void next() {
    if (finished) {
      return;
    }
    index++;
    _elapsed = 0;
  }

  /// Shows the previous frame.
  void back() {
    if (index == 0) {
      return;
    }
    index--;
    _elapsed = 0;
  }

  /// Shows [frame], clamped to the film.
  void seek(int frame) {
    index = frame.clamp(0, film.frames.length - 1);
    _elapsed = 0;
  }
}
