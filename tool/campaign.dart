import 'dart:convert';
import 'dart:io';

import 'package:libremon/core.dart';

void main(List<String> args) {
  final String source = File(args.isEmpty ? 'tool/valley.json' : args.first).readAsStringSync();
  final AdventureCatalog catalog = AdventureCatalog.decode(source);
  final Map<String, Object?> data = jsonDecode(source) as Map<String, Object?>;
  final Map<String, Object?> scenario = data['scenario']! as Map<String, Object?>;
  final List<String> path = List<String>.from(scenario['path']! as List);
  final int runs = args.length < 2 ? 10000 : int.parse(args[1]);
  final BalanceReport report = AdventureSimulator(catalog).simulate(
    path: path,
    starter: (species: scenario['starter']! as String, level: scenario['level']! as int),
    context: EncounterContext(hour: (scenario['hour']! as num).toDouble()),
    runs: runs,
    seed: 42,
  );
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert({
      'unreachable': catalog.sites.keys.toSet().difference(catalog.reachable(path.first)).toList(),
      ...report.toJson(),
    }),
  );
}
