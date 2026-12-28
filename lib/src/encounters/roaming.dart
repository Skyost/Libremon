import 'dart:math';

/// Movement for persistent encounters. The caller owns the actor's health,
/// status and saved node. Long jumps stay inside the allowed region.
class RoamingGraph<N extends Object> {
  /// A directed graph with occasional long-distance jumps.
  const RoamingGraph(this.links, {this.jumpInterval = 16}) : assert(jumpInterval > 0, 'Expected jumpInterval > 0');

  /// Ordered adjacency lists for deterministic draws.
  final Map<N, List<N>> links;

  /// One in this many moves skips the local edges.
  final int jumpInterval;

  /// Pick an allowed destination, staying put if no move is possible.
  N move(Random rng, N current, {required bool Function(N) allowed, bool far = false}) {
    bool valid(N n) => n != current && links.containsKey(n) && allowed(n);
    final List<N> choices = far || rng.nextInt(jumpInterval) == 0 ? <N>[] : (links[current] ?? <N>[]).where(valid).toList();
    if (choices.isEmpty) {
      choices.addAll(links.keys.where(valid));
    }
    return choices.isEmpty ? current : choices[rng.nextInt(choices.length)];
  }

  /// Check initial release or revival against ownership and active state.
  bool canRelease({required bool unlocked, required bool captured, required bool? active, bool revive = false}) => unlocked && !captured && (active == null || revive && !active);
}
