/// Immutable causal envelope. [cause] is the record that triggered this one.
typedef Reaction<E> = ({int id, int? cause, E event});

/// Resolves battle events synchronously, so decisions that need an
/// immediate result (damage, redirection, resources) stay deterministic.
///
/// Each resolved event owns a queue of follow-up reactions. They run in
/// order, depth first, after the event and its listeners.
final class ReactionEngine<E> {
  /// An engine that stops runaway chains after [maxDepth] nested reactions or [maxSteps] in all.
  ReactionEngine({this.maxDepth = 64, this.maxSteps = 4096});

  /// Nested reactions allowed before the engine assumes a loop.
  final int maxDepth;

  /// Events allowed within one top-level resolution.
  final int maxSteps;

  ReactionFrame<E>? _current;
  int _serial = 0;

  /// ID of the last event to start, including nested reactions.
  int get lastId => _serial;
  int _depth = 0;
  int _steps = 0;
  // Copy on subscription changes. Each active dispatch keeps its own snapshot.
  var _listeners = <void Function(E, ReactionFrame<E>)>[];
  var _observers = <void Function(Reaction<E>)>[];
  var _settled = <void Function(Reaction<E>)>[];

  /// The record being resolved, if any.
  Reaction<E>? get current => _current?.record;

  /// Called after each event is resolved, before its queued reactions.
  /// Typically abilities, held items or field effects.
  void listen(void Function(E event, ReactionFrame<E> frame) listener) => _listeners = [..._listeners, listener];

  /// Removes a listener added with `listen`.
  void unlisten(void Function(E event, ReactionFrame<E> frame) listener) => _listeners = [..._listeners]..remove(listener);

  /// Called before each event is resolved. Typically a journal or the
  /// animation queue.
  void observe(void Function(Reaction<E>) observer) => _observers = [..._observers, observer];

  /// Removes an observer added with `observe`.
  void unobserve(void Function(Reaction<E>) observer) => _observers = [..._observers]..remove(observer);

  /// Called once an event and all its reactions are resolved. Typically a
  /// journal recording the state changes caused by the event.
  void onSettled(void Function(Reaction<E>) observer) => _settled = [..._settled, observer];

  /// Removes an observer added with `onSettled`.
  void offSettled(void Function(Reaction<E>) observer) => _settled = [..._settled]..remove(observer);

  /// Resolves [event] and its reactions, with nothing to return.
  void emit(E event) => run(event, (_) {});

  /// Resolves [event] with [resolve], then the reactions it caused, and returns the result.
  T run<T>(E event, T Function(ReactionFrame<E> frame) resolve) {
    if (_depth == 0) {
      _steps = 0;
    }
    if (_depth >= maxDepth || ++_steps > maxSteps) {
      throw StateError('Reaction limit reached at $event after ${_current?.record.id}');
    }
    final ({int? cause, E event, int id}) record = (id: ++_serial, cause: _current?.record.id, event: event);
    final ReactionFrame<E> frame = ReactionFrame._(this, record, _current);
    _depth++;
    _current = frame;
    try {
      for (final void Function(Reaction<E>) notify in _observers) {
        notify(record);
      }
      final T result = resolve(frame);
      for (final void Function(E, ReactionFrame<E>) apply in _listeners) {
        apply(event, frame);
      }
      frame._drain();
      for (final void Function(Reaction<E>) notify in _settled) {
        notify(record);
      }
      return result;
    } finally {
      _current = frame._parent;
      _depth--;
    }
  }
}

/// The context of one reaction, given to listeners.
final class ReactionFrame<E> {
  ReactionFrame._(this.engine, this.record, this._parent);

  /// The engine running the reaction.
  final ReactionEngine<E> engine;

  /// The record of the reaction.
  final Reaction<E> record;
  final ReactionFrame<E>? _parent;
  final _queue = <(E, void Function(ReactionFrame<E>), bool Function()?)>[];

  /// The event being resolved.
  E get event => record.event;

  /// Runs [resolve] as a child of this event once it is resolved.
  void react(E event, [void Function(ReactionFrame<E> frame)? resolve]) => reactWhen(event, resolve ?? (_) {});

  /// Check eligibility immediately before dispatch. Skipped reactions consume
  /// neither an event ID nor a journal entry.
  void reactWhen(E event, void Function(ReactionFrame<E>) resolve, {bool Function()? when}) {
    if (engine._current != this) {
      throw StateError('Inactive reaction frame');
    }
    _queue.add((event, resolve, when));
  }

  void _drain() {
    for (var i = 0; i < _queue.length; i++) {
      final (E event, void Function(ReactionFrame<E>) resolve, bool Function()? eligible) = _queue[i];
      if (eligible == null || eligible()) {
        engine.run(event, resolve);
      }
    }
    _queue.clear();
  }
}

/// Ordered, typed subscriptions installed as a snapshot in a reaction engine.
/// The game supplies its context and optional phase or eligibility checks.
final class ReactionRules<E, C> {
  final _rules = <void Function(E, C)>[];

  /// Apply a rule to matching events after resolution and before children.
  void on<T extends E>(void Function(T, C) apply, {bool Function(T)? when}) {
    _rules.add((event, context) {
      if (event is T && (when == null || when(event))) {
        apply(event, context);
      }
    });
  }

  /// Install the current set on one engine. The returned function detaches it.
  void Function() install(ReactionEngine<E> engine, C Function(ReactionFrame<E>) context) {
    final List<void Function(E, C)> rules = _rules.toList(growable: false);
    void dispatch(E event, ReactionFrame<E> frame) {
      final C local = context(frame);
      for (final apply in rules) {
        apply(event, local);
      }
    }

    engine.listen(dispatch);
    return () => engine.unlisten(dispatch);
  }
}
