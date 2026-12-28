import 'dart:math';

import 'package:libremon/src/field/facing.dart';

/// How a character moves on its own.
class WanderBehavior {
  /// How a character moves on its own.
  const WanderBehavior({
    this.directions = Facing.values,
    this.walks = false,
    this.patrol = false,
    this.spin = 0,
  });

  /// Turns in place to look around.
  static const lookAround = WanderBehavior();

  /// Walks in any direction within its range.
  static const roam = WanderBehavior(walks: true);

  /// Walks up and down.
  static const vertical = WanderBehavior(directions: [Facing.up, Facing.down], walks: true);

  /// Walks left and right.
  static const horizontal = WanderBehavior(directions: [Facing.left, Facing.right], walks: true);

  /// Walks straight ahead and turns only when blocked, without pausing.
  static const sentry = WanderBehavior(walks: true, patrol: true);

  /// Turns on the spot, clockwise.
  static const spinClockwise = WanderBehavior(spin: 1);

  /// Turns on the spot, counter-clockwise.
  static const spinCounterClockwise = WanderBehavior(spin: 3);

  /// Alternates between two directions, for example a guard in a corner.
  const WanderBehavior.look(List<Facing> directions) : this(directions: directions);

  /// The directions it may face or walk towards.
  final List<Facing> directions;

  /// Whether it walks, or only turns.
  final bool walks;

  /// Whether it walks back and forth along its directions, in order.
  final bool patrol;

  /// Quarter turns per change of direction, clockwise. 0 picks at random.
  final int spin;

  static const List<Facing> _clockwise = [Facing.up, Facing.right, Facing.down, Facing.left];

  /// Pick the direction order once per decision, including seeded turns.
  List<Facing> options(Facing facing, Random random) {
    if (spin != 0) {
      return [_clockwise[(_clockwise.indexOf(facing) + spin) % 4]];
    }
    if (patrol) {
      return directions;
    }
    return directions.toList()..shuffle(random);
  }

  /// A sentry continues straight, then tries side lanes before turning back.
  Facing? choose(Facing facing, List<Facing> options, bool Function(Facing) allowed) {
    if (patrol && allowed(facing)) {
      return facing;
    }
    for (final f in options) {
      if (patrol && (f == facing || f == facing.opposite)) {
        continue;
      }
      if (allowed(f)) {
        return f;
      }
    }
    return patrol && allowed(facing.opposite) ? facing.opposite : null;
  }
}

/// One character wandering around its [home] cell.
class Wanderer<T> {
  /// A character [id] moving around [home] according to [behavior].
  Wanderer(
    this.id,
    this.home, {
    this.behavior = WanderBehavior.lookAround,
    this.rangeX = 1,
    this.rangeY = 1,
    this.facing = Facing.down,
    this.canTurnAway = true,
  }) : _cell = home;

  /// Identifies the character for the game.
  final T id;

  /// Where it starts and returns to.
  final Cell home;

  /// How it moves.
  final WanderBehavior behavior;

  /// How far it may walk from [home], horizontally.
  final int rangeX;

  /// How far it may walk from [home], vertically.
  final int rangeY;

  /// Whether it may turn its back to where it looked. Watchers that spot
  /// the player usually should not.
  final bool canTurnAway;

  /// The cell it stands on, or walks to.
  Cell get cell => _cell;
  set cell(Cell value) {
    if (value != _cell) {
      final Cell old = _cell;
      _cell = value;
      for (final Wanderers<T> owner in _owners) {
        owner._move(this, old, value);
      }
    }
  }

  Cell _cell;
  final _owners = <Wanderers<T>>{};

  /// The direction it faces.
  Facing facing;

  /// Seconds before its next move.
  double wait = 0;

  /// The step in progress.
  Cell? get from => _from;
  set from(Cell? value) {
    if (value != _from) {
      final Cell? old = _from;
      _from = value;
      for (final Wanderers<T> owner in _owners) {
        owner._move(this, old, value);
      }
    }
  }

  Cell? _from;

  /// Seconds into the current step.
  double elapsed = 0;

  /// Length of the current step.
  double duration = 0;

  /// Which foot leads the current step, to alternate walk frames.
  bool leftFoot = false;

  /// The facing before the last turn, while it is shown.
  Facing? turnFrom;

  /// Seconds since the last turn.
  double turnAge = 0;

  /// Whether it is between two cells.
  bool get walking => from != null;

  /// Progress of the current step, from 0 to 1.
  double get progress => from == null ? 1 : (elapsed / duration).clamp(0, 1);

  /// The direction shown during a quick turn: the old facing, a side, then
  /// the new facing, so a half turn does not look like a jump.
  Facing get shownFacing {
    final Facing? before = turnFrom;
    if (before == null || turnAge >= .115) {
      return facing;
    }
    if (turnAge < .04) {
      return before;
    }
    return before.x == 0 ? Facing.right : Facing.down;
  }
}

/// Moves wandering characters with their own random generator and clock,
/// so waiting in a town never changes encounters, captures or other draws.
class Wanderers<T> {
  /// Characters moving on their own, with a seeded generator for replays.
  Wanderers({int seed = 381, this.stepDuration = .31}) : _random = Random(seed);
  final Random _random;

  /// Seconds per step.
  final double stepDuration;
  final _all = <T, Wanderer<T>>{};
  final _byCell = <Cell, Wanderer<T>>{};
  // Keep the first occupant in declaration order, even during overlapping
  // scripted moves. Only a contested cell needs an ordered scan.
  final _shared = <Cell>{};

  void _move(Wanderer<T> w, Cell? old, Cell? next) {
    if (old != null && old != w.cell && old != w.from) {
      _remove(w, old);
    }
    if (next != null) {
      _insert(w, next);
    }
  }

  void _insert(Wanderer<T> w, Cell p) {
    final Wanderer<T>? current = _byCell[p];
    if (current == null) {
      _byCell[p] = w;
    } else if (current != w) {
      _shared.add(p);
      _byCell[p] = _all.values.firstWhere((other) => other.cell == p || other.from == p);
    }
  }

  void _remove(Wanderer<T> w, Cell p) {
    if (!_shared.remove(p)) {
      _byCell.remove(p);
      return;
    }
    _byCell.remove(p);
    for (final Wanderer<T> other in _all.values) {
      if (other == w || (other.cell != p && other.from != p)) {
        continue;
      }
      if (_byCell.containsKey(p)) {
        _shared.add(p);
        break;
      }
      _byCell[p] = other;
    }
  }

  /// Every character.
  Iterable<Wanderer<T>> get all => _all.values;

  /// The character [id], if any.
  Wanderer<T>? operator [](T id) => _all[id];

  /// Adds a character, replacing one with the same id.
  void add(Wanderer<T> w) {
    w.wait = .8 + _random.nextDouble() * 2;
    if (_all[w.id] case final old?) {
      old._owners.remove(this);
      _remove(old, old.cell);
      if (old.from != null && old.from != old.cell) {
        _remove(old, old.from!);
      }
    }
    _all[w.id] = w;
    w._owners.add(this);
    _insert(w, w.cell);
    if (w.from case final p?) {
      _insert(w, p);
    }
  }

  /// Removes every character.
  void clear() {
    for (final Wanderer<T> w in _all.values) {
      w._owners.remove(this);
    }
    _all.clear();
    _byCell.clear();
    _shared.clear();
  }

  /// The character standing on [p], or leaving it.
  Wanderer<T>? at(Cell p) => _byCell[p];

  /// Advances every character. [canEnter] decides whether one may step
  /// from a cell to the next: check the terrain, other characters and the
  /// player there. Pass [idle] false during a cutscene or a menu: steps in
  /// progress finish, but no new one starts.
  ///
  /// [canStart] may freeze individual actors while their last step finishes.
  /// [onMove] mirrors a newly occupied cell into a game-specific model.
  /// Returning true from [onStop] interrupts the tick, for example on a sighting.
  /// [shownFacing] lets a conversation temporarily override the patrol direction.
  ///
  /// Returns the characters that just stopped, after a step or a turn, so
  /// the game can check what they now see.
  List<Wanderer<T>> tick(
    double dt, {
    required bool Function(Wanderer<T> w, Cell from, Cell to) canEnter,
    bool idle = true,
    bool Function(Wanderer<T>)? canStart,
    void Function(Wanderer<T>)? onMove,
    void Function(Wanderer<T>)? onTurn,
    bool Function(Wanderer<T>)? onStop,
    Facing Function(Wanderer<T>)? shownFacing,
  }) {
    final settled = <Wanderer<T>>[];
    for (final Wanderer<T> w in _all.values) {
      if (w.turnFrom != null) {
        w.turnAge += dt;
        if (!idle || w.turnAge >= .115) {
          w.turnFrom = null;
        }
      }
      if (w.from != null) {
        w.elapsed += dt;
        if (w.elapsed < w.duration) {
          continue;
        }
        w.from = null;
        settled.add(w);
        if (onStop?.call(w) ?? false) {
          break;
        }
      }
      if (!idle || !(canStart?.call(w) ?? true)) {
        continue;
      }
      w.wait -= dt;
      if (w.wait > 0) {
        continue;
      }
      final WanderBehavior b = w.behavior;
      w.wait = b.patrol ? .22 : .95 + _random.nextDouble() * 2.2;
      final List<Facing> options = b.options(w.facing, _random);
      bool allowed(Facing f) {
        final Point<int> p = w.cell + f.delta;
        return (p.x - w.home.x).abs() <= w.rangeX && (p.y - w.home.y).abs() <= w.rangeY && canEnter(w, w.cell, p);
      }

      final Facing? move = b.walks && w.rangeX + w.rangeY > 0 ? b.choose(w.facing, options, allowed) : null;
      if (move != null) {
        w
          ..from = w.cell
          ..cell = w.cell + move.delta
          ..facing = move
          ..elapsed = 0
          ..duration = stepDuration
          ..turnFrom = null
          ..leftFoot = !w.leftFoot;
        onMove?.call(w);
      } else {
        final Facing next = options.firstWhere((f) => f != w.facing, orElse: () => options.first);
        final Facing before = shownFacing?.call(w) ?? w.facing;
        if (before == next.opposite && w.canTurnAway) {
          w.turnFrom = before;
          w.turnAge = 0;
        }
        w.facing = next;
        onTurn?.call(w);
        settled.add(w);
        if (onStop?.call(w) ?? false) {
          break;
        }
      }
    }
    return settled;
  }
}
