import 'dart:collection';

/// A portal is traversed only after a physical landing. A warp, a border
/// crossing and a save restore have different entry semantics.
enum Trigger {
  /// The player leaves a map.
  leave,

  /// The player enters a map.
  enter,

  /// The player lands on a portal.
  portal,

  /// The player enters a named region.
  region,

  /// The player crosses a seam to another map.
  border,

  /// The player lands after a warp, a jump or a slide.
  landing,

  /// The player takes a step.
  step,

  /// The player steps on a kind of terrain.
  terrain,

  /// The player talks to someone or uses something.
  interact,

  /// The player looks at something.
  examine,
}

/// A trigger and the key it applies to, such as a cell or an object id.
typedef RouteKey = (Trigger, String);

/// Why a rule would or would not run.
typedef EventCheck = ({String id, List<String> blockedBy, bool delegated});

/// A rule that ran.
typedef EventTrace = ({RouteKey route, String id});

/// Predicates must be free of side effects, including random draws.
class EventRule<C> {
  /// A rule [id] for [route].
  EventRule(
    this.id,
    this.route,
    void Function(C) run, {
    this.priority = 0,
    Map<String, bool Function(C)> when = const {},
  }) : when = Map.unmodifiable(when),
       delegated = false,
       _handle = ((context, _) {
         run(context);
         return true;
       });

  /// A domain can decline a request. Such handlers must never be executed
  /// during inspection. Omitting the key subscribes to the whole trigger.
  EventRule.handler(
    this.id,
    Trigger trigger,
    this._handle, {
    String? key,
    this.priority = 0,
    Map<String, bool Function(C)> when = const {},
  }) : route = (trigger, key ?? '*'),
       delegated = true,
       when = Map.unmodifiable(when);

  /// Identifies the rule.
  final String id;

  /// What starts it.
  final RouteKey route;

  /// Higher priorities are tried first.
  final int priority;

  /// Named conditions that must all hold.
  final Map<String, bool Function(C)> when;

  /// Whether another system handles it, such as a battle.
  final bool delegated;
  final bool Function(C, String) _handle;
}

typedef _Ranked<C> = (int, EventRule<C>);

/// Stores each rule once, including wildcards shared by every route.
/// Unknown incoming keys never create new entries.
class EventCatalog<C> {
  /// The rules, indexed by route.
  EventCatalog(Iterable<EventRule<C>> rules) {
    final ids = <String>{};
    for (final (order, rule) in rules.indexed) {
      if (!ids.add(rule.id)) {
        throw ArgumentError('Duplicate event: ${rule.id}');
      }
      (_index[rule.route] ??= []).add((order, rule));
    }
    for (final List<_Ranked<C>> group in _index.values) {
      if (group.length > 1) {
        group.sort(_compare);
      }
    }
  }

  final _index = <RouteKey, List<_Ranked<C>>>{};

  int _compare(_Ranked<C> a, _Ranked<C> b) {
    final int priority = b.$2.priority.compareTo(a.$2.priority);
    return priority != 0 ? priority : a.$1.compareTo(b.$1);
  }

  Iterable<_Ranked<C>>? _lookup(RouteKey route) {
    final List<_Ranked<C>>? exact = _index[route];
    final List<_Ranked<C>>? shared = _index[(route.$1, '*')];
    if (exact == null || route.$2 == '*') {
      return shared;
    }
    return shared == null ? exact : _merge(exact, shared);
  }

  // A dispatch can stop on the first successful handler without merging
  // the remainder or duplicating every shared rule for every exact key.
  Iterable<_Ranked<C>> _merge(List<_Ranked<C>> exact, List<_Ranked<C>> shared) sync* {
    var i = 0;
    for (final _Ranked<C> item in exact) {
      while (i < shared.length && _compare(shared[i], item) < 0) {
        yield shared[i++];
      }
      yield item;
    }
    while (i < shared.length) {
      yield shared[i++];
    }
  }
}

/// Finds the rule to run for an event.
class EventRouter<C> {
  /// A router for [rules], remembering the last [historyLimit] events.
  EventRouter(Iterable<EventRule<C>> rules, {int historyLimit = 32}) : this.fromCatalog(EventCatalog(rules), historyLimit: historyLimit);

  /// A router for an existing catalog.
  EventRouter.fromCatalog(this._catalog, {this.historyLimit = 32}) {
    if (historyLimit < 0) {
      throw RangeError.value(historyLimit);
    }
  }

  final EventCatalog<C> _catalog;

  /// How many past events [history] keeps.
  final int historyLimit;
  final _history = Queue<EventTrace>();

  /// The latest rules that ran, oldest first.
  List<EventTrace> get history => List.unmodifiable(_history);

  /// Forgets the rules that ran.
  void clearHistory() => _history.clear();

  /// Explains, for every rule of [route], what blocks it.
  List<EventCheck> inspect(RouteKey route, C context, {bool includeHandlers = false}) => [
    for (final (_, rule) in _catalog._lookup(route) ?? <_Ranked<C>>[])
      if (!rule.delegated || includeHandlers)
        (
          id: rule.id,
          delegated: rule.delegated,
          blockedBy: [
            for (final check in rule.when.entries)
              if (!check.value(context)) check.key,
          ],
        ),
  ];

  /// Only the first accepted event runs. Ties follow declaration order.
  bool dispatch(RouteKey route, C context) {
    final Iterable<_Ranked<C>>? bucket = _catalog._lookup(route);
    if (bucket == null) {
      return false;
    }
    for (final (_, rule) in bucket) {
      if (rule.when.values.any((test) => !test(context))) {
        continue;
      }
      if (!rule._handle(context, route.$2)) {
        continue;
      }
      if (historyLimit > 0) {
        if (_history.length == historyLimit) {
          _history.removeFirst();
        }
        _history.add((route: route, id: rule.id));
      }
      return true;
    }
    return false;
  }
}
