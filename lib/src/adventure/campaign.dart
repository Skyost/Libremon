import 'dart:math';

import 'package:libremon/encounters.dart';
import 'package:libremon/progression.dart';
import 'package:libremon/src/adventure/catalog.dart';

/// Current combatant in a simulated itinerary.
typedef Adventurer = ({String species, int level});

/// Outcome supplied by the game's rules or the reference duel.
typedef CampaignResult = ({bool won, int turns, int levels});

/// A game can resolve each encounter on its own isolated combat state.
typedef CampaignBattle = CampaignResult Function(AdventureCatalog catalog, Adventurer hero, Encounter<String> foe, Random random);

/// A deterministic-by-seed reference model for tuning small scenarios.
/// Both combatants start each fight at full health and use their strongest move.
CampaignResult referenceDuel(AdventureCatalog catalog, Adventurer hero, Encounter<String> foe, Random random) {
  int health(Adventurer a) => trainedStat(base: catalog.species[a.species]!.health, potential: 0, effort: 0, level: a.level, health: true);
  int power(Adventurer a) => catalog.species[a.species]!.skills.map((id) => catalog.skills[id]!).reduce(max);
  int hit(int strength, int level) => max(1, (strength + level) * (85 + random.nextInt(16)) ~/ 600);
  int ally = health(hero);
  int enemy = health(foe);
  final int attack = power(hero);
  final int defense = power(foe);
  var turns = 0;
  while (ally > 0 && enemy > 0) {
    turns++;
    enemy -= hit(attack, hero.level);
    if (enemy > 0) {
      ally -= hit(defense, foe.level);
    }
  }
  return (won: enemy <= 0, turns: turns, levels: enemy <= 0 ? 1 : 0);
}

/// Aggregate measurements. Counts are kept alongside the rates for small samples.
class BalanceReport {
  BalanceReport._(this.runs);

  /// Independent journeys started.
  final int runs;

  /// Journeys that reached the end of the itinerary.
  int completed = 0;

  /// Number of individual encounters.
  int battles = 0;

  /// Number of those encounters won.
  int wins = 0;

  /// Total turns simulated.
  int turns = 0;

  /// Total value of one-time site rewards.
  int income = 0;

  /// Total expenditure including unsuccessful attempts.
  int spent = 0;

  /// Encounter counts by species.
  final encounters = <String, int>{};

  /// Number of journeys ending at each site.
  final stopped = <String, int>{};

  /// Visits including revisits.
  final visits = <String, int>{};

  /// Species and levels on completing or abandoning a journey.
  final finishes = <Adventurer, int>{};

  /// Fraction of fights won.
  double get winRate => battles == 0 ? 0 : wins / battles;

  /// Net coin return per attempt.
  double get netReturn => (income - spent) / runs;

  /// Machine-readable summaries for comparisons with another seed or data set.
  Map<String, Object?> toJson() => {
    'runs': runs,
    'completed': completed,
    'completionRate': completed / runs,
    'battles': battles,
    'wins': wins,
    'winRate': winRate,
    'meanTurns': battles == 0 ? 0 : turns / battles,
    'income': income,
    'spent': spent,
    'netReturn': netReturn,
    'encounters': encounters,
    'frequency': {for (final e in encounters.entries) e.key: e.value / battles},
    'visits': visits,
    'stopped': stopped,
    'failureRate': {for (final e in visits.entries) e.key: (stopped[e.key] ?? 0) / e.value},
    'finishes': [
      for (final e in finishes.entries) {'species': e.key.species, 'level': e.key.level, 'count': e.value},
    ],
  };
}

/// Seeded campaigns. Gate checks precede payment, battle and progression.
/// Item purchases are consumed on entry and may trigger an evolution.
class AdventureSimulator {
  /// Accept custom battle rules without importing a widget or a renderer.
  const AdventureSimulator(this.catalog, {this.battle = referenceDuel});

  /// Validated content.
  final AdventureCatalog catalog;

  /// Battle resolver used by this experiment.
  final CampaignBattle battle;

  /// Run the same route with independent random streams per attempt.
  BalanceReport simulate({
    required List<String> path,
    required Adventurer starter,
    required EncounterContext context,
    int runs = 1,
    int seed = 0,
    int funds = 0,
    Set<String> inventory = const {},
    Set<String> party = const {},
  }) {
    if (runs <= 0 ||
        path.isEmpty ||
        funds < 0 ||
        starter.level < 1 ||
        !catalog.species.containsKey(starter.species) ||
        !inventory.every(catalog.items.containsKey) ||
        !party.every(catalog.species.containsKey)) {
      throw ArgumentError('Invalid campaign');
    }
    for (final (i, id) in path.indexed) {
      if (!catalog.sites.containsKey(id) || i > 0 && !catalog.sites[path[i - 1]]!.exits.contains(id)) {
        throw ArgumentError('Invalid route at $id');
      }
    }
    final report = BalanceReport._(runs);
    void count<K>(Map<K, int> table, K key) => table.update(key, (n) => n + 1, ifAbsent: () => 1);
    for (var run = 0; run < runs; run++) {
      final random = Random(seed + run);
      final keys = {...inventory};
      final claimed = <String>{};
      Adventurer hero = starter;
      int money = funds;
      var finished = true;
      for (final String id in path) {
        count(report.visits, id);
        final AdventureSite site = catalog.sites[id]!;
        final int cost = catalog.items[site.purchase] ?? 0;
        if (!keys.containsAll(site.requires) || money < cost) {
          count(report.stopped, id);
          finished = false;
          break;
        }
        money -= cost;
        report.spent += cost;
        final Encounter<String>? enemy = site.encounters.draw(context, random);
        if (enemy != null) {
          count(report.encounters, enemy.species);
          report.battles++;
          final CampaignResult outcome = battle(catalog, hero, enemy, random);
          if (outcome.turns < 0 || outcome.levels < 0) {
            throw StateError('Invalid battle result');
          }
          report.turns += outcome.turns;
          if (!outcome.won) {
            count(report.stopped, id);
            finished = false;
            break;
          }
          report.wins++;
          hero = (species: hero.species, level: hero.level + outcome.levels);
        }
        final String? evolution = catalog.species[hero.species]!.evolutions.resolve(EvolutionFacts(level: hero.level, item: site.purchase, location: id, party: party));
        if (evolution != null) {
          hero = (species: evolution, level: hero.level);
        }
        keys.addAll(site.grants);
        if (claimed.add(id)) {
          money += site.reward;
          report.income += site.reward;
        }
      }
      if (finished) {
        report.completed++;
      }
      count(report.finishes, hero);
    }
    return report;
  }
}
