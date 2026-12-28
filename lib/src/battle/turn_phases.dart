/// Run global and per-actor phases against a single snapshot of turn order.
/// [P] is the game's phase identifier. The dispatch hook can wrap every step
/// in a reaction scope and record its causal history.
final class TurnPhases<P, A extends Object> {
  /// Capture the order before any effects can change it.
  TurnPhases(Iterable<A> actors, this._dispatch) : _order = List.unmodifiable(actors);

  final List<A> _order;
  final void Function(P phase, A? actor, void Function() run) _dispatch;

  /// Run one field or side-wide step.
  void global(P phase, void Function() run) => _dispatch(phase, null, run);

  /// Run one step for all actors, optionally including additional positions
  /// (for example a delayed heal whose original recipient has fainted).
  void each(P phase, void Function(A) run, {Iterable<A>? extra}) {
    for (final A actor in extra == null ? _order : [..._order, ...extra]) {
      _dispatch(phase, actor, () => run(actor));
    }
  }

  /// Run a sequence per actor before proceeding to the next actor. This
  /// differs from calling [each] repeatedly for all actors in turn.
  void grouped(List<(P, void Function(A))> steps) {
    for (final A actor in _order) {
      for (final (phase, run) in steps) {
        _dispatch(phase, actor, () => run(actor));
      }
    }
  }
}
