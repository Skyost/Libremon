/// Serializes calls to a single player. A null request pauses without
/// discarding the decoded cue. New requests supersede queued selections.
class PlaybackQueue<C extends Object> {
  /// Applies cue changes one at a time, skipping those overtaken by a newer one.
  PlaybackQueue({
    required this.load,
    required this.pause,
    required this.resume,
    required this.release,
    required this.onError,
    this.mix,
    this.prepare,
  });

  /// Loads and plays [cue], replacing the previous one.
  final Future<void> Function(C cue, C? previous) load;

  /// Pauses playback.
  final Future<void> Function() pause;

  /// Resumes playback.
  final Future<void> Function() resume;

  /// Releases the player.
  final Future<void> Function() release;

  /// Adjusts the mix of [cue] to a mood, without reloading it.
  final Future<void> Function(C cue, int mood)? mix;

  /// Prepares the player before the first cue.
  final Future<void> Function()? prepare;

  /// Reports a cue that could not be played.
  final void Function(C? cue, Object error) onError;

  C? _wanted;
  C? _loaded;
  int _mood = 0;
  bool _closed = false;
  bool _playing = false;
  bool _failed = false;
  Future<void> _pending = Future.value();

  /// Whether [dispose] was called.
  bool get closed => _closed;

  /// The cue requested last.
  C? get wanted => _wanted;

  /// The cue playing now.
  C? get loaded => _loaded;

  /// Completes once every pending change has been applied.
  Future<void> get settled => _pending;

  /// Requests [cue], or silence when null, with [mood] for the mix.
  void select(C? cue, {int mood = 0}) {
    if (_closed || !_failed && _wanted == cue && mood == _mood) {
      return;
    }
    _failed = false;
    _wanted = cue;
    _mood = mood;
    bool current() => !_closed && _wanted == cue && _mood == mood;
    _pending = _pending
        .then((_) async {
          if (!current()) {
            return;
          }
          if (cue == null) {
            if (_playing) {
              await pause();
            }
            _playing = false;
            return;
          }
          if (_loaded != cue) {
            await load(cue, _loaded);
            _loaded = cue;
            _playing = false;
          }
          if (current() && mix != null) {
            await mix!(cue, mood);
          }
          if (!current() || _playing) {
            return;
          }
          if (prepare != null) {
            await prepare!();
          }
          if (!current()) {
            return;
          }
          await resume();
          _playing = true;
        })
        .catchError((Object error) {
          if (current()) {
            _failed = true;
          }
          onError(cue, error);
        });
  }

  /// Stops and releases the player once pending changes are done.
  Future<void> dispose() {
    if (!_closed) {
      _closed = true;
      _pending = _pending.then((_) => release());
    }
    return _pending;
  }
}
