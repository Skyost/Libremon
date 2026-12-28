import 'dart:math';

/// Progress of an animation phase starting at [start] and lasting [span]
/// seconds, clamped between 0 and 1.
double phase(double elapsed, double start, double span) => span <= 0 ? (elapsed >= start ? 1 : 0) : ((elapsed - start) / span).clamp(0.0, 1.0);

/// What the battle screen needs to know about a combatant to animate it.
/// [stages] are stat modifiers; [status] is any comparable value, such as
/// an enum of conditions, or null when healthy.
typedef CombatantState = ({int health, int maxHealth, List<int> stages, Object? status});

/// The animation state of one combatant on screen.
///
/// Presentation only: each frame, [observe] compares the combatant with
/// the previous frame and starts the matching animations. A hit, a stat
/// change, a new status or a faint is shown whatever caused it, so a
/// single action that changes several combatants animates them all, and
/// nothing is ever derived from the name of a technique.
class CombatPose<T> {
  /// The pose of [combatant], entering in [state], replacing [outgoing].
  CombatPose(this.combatant, CombatantState state, {this.outgoing}) : _health = state.health, _stages = List.of(state.stages), _status = state.status, fellOnEntry = state.health == 0;

  /// The combatant shown.
  final T combatant;

  /// The combatant being withdrawn, while [recall] runs.
  T? outgoing;

  /// Whether it entered with no health left, for example after an entry
  /// hazard: the faint waits for the arrival to finish.
  final bool fellOnEntry;

  int _health;
  final List<int> _stages;
  Object? _status;

  /// Seconds since it entered.
  double age = 0;

  /// Seconds since the last hit.
  double hitAge = 1;

  /// Seconds since the last stat change.
  double changeAge = 1;

  /// Seconds since the last status change.
  double statusAge = 1;

  /// Strength of the last hit, from .3 to 1.
  double force = 0;

  /// Whether the last stat change raised or lowered something.
  bool up = false;

  /// Whether the last stat change lowered something.
  bool down = false;

  /// Duration of the arrival, before a faint on entry plays.
  double arrival = .6;

  /// The withdrawal of [outgoing], from 0 to 1.
  double get recall => outgoing == null ? 1 : phase(age, 0, .22);

  /// The collapse, from 0 to 1. Zero while the combatant has health.
  double get faint => _health > 0 ? 0 : phase(fellOnEntry ? age - arrival + .35 : hitAge, .13, .37);

  /// The recoil of a hit: rises then falls back, scaled by [force].
  double get impact => hitAge >= .275 ? 0 : sin(pi * phase(hitAge, .045, .23)) * force;

  /// The stat change animation, from 0 to 1.
  double get change => phase(changeAge, .04, .52);

  /// The status change animation, from 0 to 1.
  double get status => phase(statusAge, .06, .52);

  /// The status shown since the last change.
  Object? get currentStatus => _status;

  /// Compares [state] with the previous frame. [power] is the strength of
  /// the attack being shown, 0 for indirect damage, which hits a little
  /// earlier. Returns true when the combatant just fainted.
  bool observe(CombatantState state, {double power = 0}) {
    final bool fell = state.health == 0 && _health > 0;
    if (state.health < _health) {
      final double lost = (_health - state.health) / max(1, state.maxHealth);
      force = (.25 + power / 240 + lost).clamp(.3, 1.0);
      hitAge = power > 0 ? -.1 : 0;
    }
    _health = state.health;
    var gain = false;
    var loss = false;
    for (var i = 0; i < min(_stages.length, state.stages.length); i++) {
      if (state.stages[i] > _stages[i]) {
        gain = true;
      }
      if (state.stages[i] < _stages[i]) {
        loss = true;
      }
      _stages[i] = state.stages[i];
    }
    if (gain || loss) {
      up = gain;
      down = loss;
      changeAge = 0;
    }
    if (state.status != _status) {
      _status = state.status;
      statusAge = 0;
    }
    return fell;
  }

  /// Advances the animations by [dt] seconds.
  void tick(double dt) {
    age += dt;
    if (recall >= 1) {
      outgoing = null;
    }
    hitAge += dt;
    changeAge += dt;
    statusAge += dt;
  }
}

/// The poses of every combatant on screen, by slot, plus the opening of
/// the battle.
class CombatStage<T> {
  /// A stage whose opening lasts [intro] seconds.
  CombatStage({this.intro = .34});

  /// Length of the opening, during which nothing else animates.
  final double intro;

  /// The pose of each combatant, by slot.
  final slots = <int, CombatPose<T>>{};
  double _opening = 0;

  /// The opening, from 0 to 1.
  double get opening => phase(_opening, 0, intro);

  /// Whether the opening is still playing.
  bool get revealing => opening < 1;

  /// Skips the opening.
  void reveal() => _opening = intro;

  /// Starts a new battle.
  void reset() {
    slots.clear();
    _opening = 0;
  }

  /// Updates the poses from the combatants in each slot. A new combatant
  /// in a slot starts a new pose, withdrawing the previous one if it still
  /// stands. Returns the combatants that just fainted, for example to play
  /// their cry.
  List<T> sync(
    Map<int, T> active,
    CombatantState Function(T combatant) read, {
    double power = 0,
  }) {
    final fainted = <T>[];
    for (final MapEntry(key: slot, value: combatant) in active.entries) {
      final CombatPose<T>? old = slots[slot];
      if (old == null || !identical(old.combatant, combatant)) {
        final T? prior = old?.combatant;
        slots[slot] = CombatPose(
          combatant,
          read(combatant),
          outgoing: prior != null && read(prior).health > 0 ? prior : null,
        );
      } else if (old.observe(read(combatant), power: power)) {
        fainted.add(combatant);
      }
    }
    slots.removeWhere((slot, _) => !active.containsKey(slot));
    return fainted;
  }

  /// Advances the opening, then every pose, by [dt] seconds.
  void tick(double dt) {
    if (revealing) {
      _opening += dt;
      return;
    }
    for (final CombatPose<T> pose in slots.values) {
      pose.tick(dt);
    }
  }
}
