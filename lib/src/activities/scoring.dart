/// Rank shared with every rival on the same score.
int sharedRank(int score, Iterable<int> rivals) => 1 + rivals.where((v) => v > score).length;

/// The judge picks the last remaining candidate on equal scores. Each swap
/// changes the tie order for the next podium position.
List<T> podiumOrder<T>(Iterable<T> entries, int Function(T) score, {int places = 3}) {
  final List<T> ranks = entries.toList();
  for (var i = 0; i < places && i < ranks.length; i++) {
    var best = i;
    for (int j = i + 1; j < ranks.length; j++) {
      if (score(ranks[j]) >= score(ranks[best])) {
        best = j;
      }
    }
    final T first = ranks[best];
    ranks[best] = ranks[i];
    ranks[i] = first;
  }
  return ranks;
}

/// Index zero represents no completed set. The last tier repeats indefinitely.
class SeriesRewards {
  /// Rewards for a series of [length] wins: [tiers] by number of wins, plus [milestones].
  const SeriesRewards(this.length, this.tiers, {this.milestones = const {}}) : assert(length > 0, 'A series needs at least one round');

  /// Number of rounds in a series.
  final int length;

  /// The reward for each number of wins, from the first.
  final List<int> tiers;

  /// Extra rewards for reaching a number of wins.
  final Map<int, int> milestones;

  /// The reward for [wins] wins, milestones included.
  int payout(int wins) {
    if (wins <= 0 || wins % length != 0) {
      return 0;
    }
    return milestones[wins] ?? tiers[(wins ~/ length).clamp(0, tiers.length - 1)];
  }
}
