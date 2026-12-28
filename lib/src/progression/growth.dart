/// Applies [gained] experience. [threshold] gives the total experience
/// needed to reach a level. The result is a pure projection, shared by
/// previews and by level-up effects.
({int level, int xp}) growth({
  required int level,
  required int xp,
  required int gained,
  required int Function(int) threshold,
  int maxLevel = 100,
}) {
  final int total = threshold(level) + xp + gained;
  var reached = level;
  while (reached < maxLevel && threshold(reached + 1) <= total) {
    reached++;
  }
  return (level: reached, xp: reached == maxLevel ? 0 : total - threshold(reached));
}
