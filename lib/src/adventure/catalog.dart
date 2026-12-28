import 'dart:convert';

import 'package:libremon/encounters.dart';
import 'package:libremon/progression.dart';

typedef _Row = Map<String, Object?>;

/// Data for a playable species. Skills are ordered by the content author.
typedef SpeciesSpec = ({int health, List<String> skills, EvolutionTable<String, EvolutionFacts<String>> evolutions});

/// Entering a site can require permanent keys, a purchase or a victory.
typedef AdventureSite = ({List<String> exits, Set<String> requires, Set<String> grants, String? purchase, int reward, EncounterTable<String> encounters});

Never _bad(String field) => throw FormatException('Invalid or missing $field');
String _id(Object? value, String field) => value is String && value.trim().isNotEmpty ? value : _bad(field);
int _number(_Row row, String name, {int? fallback, int min = 0, int? max}) {
  final Object? value = row.containsKey(name) ? row[name] : fallback;
  return value is int && value >= min && (max == null || value <= max) ? value : _bad(name);
}

List<Object?> _list(_Row row, String name, {bool optional = false}) {
  final Object? value = row[name];
  if (optional && !row.containsKey(name)) {
    return const [];
  }
  return value is List<Object?> ? value : _bad(name);
}

Iterable<_Row> _rows(_Row row, String name, {bool optional = false}) sync* {
  for (final Object? value in _list(row, name, optional: optional)) {
    yield value is _Row ? value : _bad(name);
  }
}

Map<String, _Row> _index(_Row data, String section) {
  final rows = <String, _Row>{};
  for (final _Row row in _rows(data, section)) {
    final String id = _id(row['id'], '$section.id');
    if (rows.containsKey(id)) {
      throw FormatException('Duplicate $section.$id');
    }
    rows[id] = row;
  }
  return rows;
}

String _ref(Object? name, Map<String, Object?> index, String field) {
  final String id = _id(name, field);
  if (!index.containsKey(id)) {
    throw FormatException('Unknown $field $id');
  }
  return id;
}

/// Validated, forward-reference-friendly catalogues. No Flutter asset bundle
/// is required, so tools can read the same JSON as the game.
class AdventureCatalog {
  AdventureCatalog._(this.skills, this.items, this.species, this.sites);

  /// Base power by skill ID.
  final Map<String, int> skills;

  /// Unit prices by item ID.
  final Map<String, int> items;

  /// Species keyed by stable IDs.
  final Map<String, SpeciesSpec> species;

  /// Named locations and their directed travel links.
  final Map<String, AdventureSite> sites;

  /// Decode the versioned interchange format.
  factory AdventureCatalog.decode(String source) {
    final Object? data = jsonDecode(source);
    if (data is! _Row) {
      _bad('catalog');
    }
    return AdventureCatalog.fromJson(data);
  }

  /// Build indices before checking cross-references, including later rows.
  factory AdventureCatalog.fromJson(Map<String, Object?> data) {
    if (data['version'] != 1 || data['version'] is! int) {
      _bad('version');
    }
    final Map<String, int> skills = _index(data, 'skills').map((id, row) => MapEntry(id, _number(row, 'power')));
    final Map<String, int> items = _index(data, 'items').map((id, row) => MapEntry(id, _number(row, 'price')));
    final Map<String, _Row> monsters = _index(data, 'species');
    final Map<String, _Row> sites = _index(data, 'sites');

    EvolutionRule<String, EvolutionFacts<String>> branch(_Row row) {
      final String target = _ref(row['to'], monsters, 'evolution');
      final int level = _number(row, 'level', fallback: 1, min: 1);
      final String? item = row.containsKey('item') ? _ref(row['item'], items, 'evolution.item') : null;
      final String? place = row.containsKey('site') ? _ref(row['site'], sites, 'evolution.site') : null;
      final String? ally = row.containsKey('ally') ? _ref(row['ally'], monsters, 'evolution.ally') : null;
      return EvolutionRule(target, Condition((f) => f.level >= level && (item == null || f.item == item) && (place == null || f.location == place) && (ally == null || f.party.contains(ally))));
    }

    SpeciesSpec creature(_Row row) {
      final List<String> moves = [for (final Object? id in _list(row, 'skills')) _ref(id, skills, 'skill')];
      if (moves.isEmpty) {
        _bad('species.skills');
      }
      return (health: _number(row, 'health', min: 1), skills: List.unmodifiable(moves), evolutions: EvolutionTable(_rows(row, 'evolutions', optional: true).map(branch)));
    }

    EncounterSlot<String> slot(_Row row) {
      final int low = _number(row, 'min', min: 1);
      final int high = _number(row, 'max', min: low, fallback: low);
      final int start = _number(row, 'start', fallback: 0, max: 23);
      final int end = _number(row, 'end', fallback: 24, max: 24);
      final Weather? weather = row.containsKey('weather') ? Weather.values.asNameMap()[row['weather']] ?? _bad('weather') : null;
      final String? event = row.containsKey('event') ? _id(row['event'], 'event') : null;
      return EncounterSlot(
        _ref(row['species'], monsters, 'encounter.species'),
        weight: _number(row, 'weight', min: 1),
        minLevel: low,
        maxLevel: high,
        priority: _number(row, 'priority', fallback: 0),
        when: (c) => c.during(start.toDouble(), end.toDouble()) && (weather == null || c.weather == weather) && (event == null || c.events.contains(event)),
      );
    }

    AdventureSite site(_Row row) {
      Set<String> keys(String name) => Set.unmodifiable(_list(row, name, optional: true).map((id) => _ref(id, items, name)));
      return (
        exits: List.unmodifiable(_list(row, 'exits', optional: true).map((id) => _ref(id, sites, 'site'))),
        requires: keys('requires'),
        grants: keys('grants'),
        purchase: row.containsKey('purchase') ? _ref(row['purchase'], items, 'purchase') : null,
        reward: _number(row, 'reward', fallback: 0),
        encounters: EncounterTable(_rows(row, 'encounters', optional: true).map(slot)),
      );
    }

    return AdventureCatalog._(
      Map.unmodifiable(skills),
      Map.unmodifiable(items),
      Map.unmodifiable(monsters.map((k, r) => MapEntry(k, creature(r)))),
      Map.unmodifiable(sites.map((k, r) => MapEntry(k, site(r)))),
    );
  }

  /// Static reachability with persistent item grants. Revisit locked exits
  /// when a later location grants their key. Combat and gold are ignored.
  Set<String> reachable(String start, {Set<String> inventory = const {}}) {
    if (!sites.containsKey(start)) {
      throw ArgumentError.value(start);
    }
    final keys = {...inventory};
    final seen = <String>{};
    final pending = {start};
    while (pending.isNotEmpty) {
      final String? next = pending.where((id) => keys.containsAll(sites[id]!.requires)).firstOrNull;
      if (next == null) {
        break;
      }
      pending.remove(next);
      seen.add(next);
      final AdventureSite site = sites[next]!;
      keys.addAll(site.grants);
      pending.addAll(site.exits.where((id) => !seen.contains(id)));
    }
    return seen;
  }
}
