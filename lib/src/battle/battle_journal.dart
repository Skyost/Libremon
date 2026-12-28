import 'dart:convert';
import 'dart:math';

import 'package:libremon/src/battle/reaction_engine.dart';

/// A replay produced a different row than the recording.
final class JournalDivergence implements Exception {
  /// Where a replay first differs from the journal.
  const JournalDivergence(this.index, this.path, this.expected, this.actual);

  /// The row where it differs.
  final int index;

  /// Where the rows differ, such as `row.after.hp`.
  final String path;

  /// The value recorded.
  final Object? expected;

  /// The value of the replay.
  final Object? actual;
  @override
  String toString() => 'Row $index, $path: expected $expected, got $actual';
}

/// Path of the first structural difference between two replay values.
String? journalDifference(Object? a, Object? b, String path) {
  if (a == b) {
    return null;
  }
  if (a is Map && b is Map) {
    for (final Object? k in {...a.keys, ...b.keys}) {
      if (!a.containsKey(k) || !b.containsKey(k)) {
        return '$path.$k';
      }
      final String? diff = journalDifference(a[k], b[k], '$path.$k');
      if (diff != null) {
        return diff;
      }
    }
    return null;
  }
  if (a is List && b is List) {
    if (a.length != b.length) {
      return '$path.length';
    }
    for (var i = 0; i < a.length; i++) {
      final String? diff = journalDifference(a[i], b[i], '$path[$i]');
      if (diff != null) {
        return diff;
      }
    }
    return null;
  }
  return path;
}

Object? _copy(Object? json) => jsonDecode(jsonEncode(json));

/// One ordered stream of everything that happens in a battle: commands,
/// events with their cause, state changes, random draws and checkpoints.
///
/// A replay re-executes the recorded commands and checks every row it
/// produces against the recording, so a change in the rules is caught at
/// the first diverging row, with the exact path of the difference. A
/// replay never copies recorded health, damage or statuses.
final class BattleJournal {
  /// Records a new battle starting from [initial], a JSON description of
  /// the teams and the field.
  BattleJournal(Map<String, Object?> initial) : _initial = _copy(initial) as Map<String, Object?>, _expected = null;

  BattleJournal._replay(this._initial, this._expected);

  final Map<String, Object?> _initial;
  List<Object?>? _expected;

  /// Continue a completely verified history as an independent simulation.
  /// Supply a new random source for subsequent commands.
  void resumeRecording() {
    if (_expected == null || _expected!.length != _rows.length) {
      throw StateError('Incomplete replay');
    }
    _expected = null;
  }

  final _rows = <Map<String, Object?>>[];
  String? _prefix;

  /// Freeze the recorded prefix as an immutable string. VM continuations can
  /// share it without copying every row. Decode only for export or inspection.
  void packHistory() {
    if (replaying) {
      throw StateError('Finish replay before packing');
    }
    if (_rows.isNotEmpty) {
      _prefix = jsonEncode(rows);
      _rows.clear();
    }
  }

  Map<String, Object?> Function()? _snapshot;
  Map<String, Object?>? _last;

  /// The state when recording started.
  Map<String, Object?> get initial => _copy(_initial) as Map<String, Object?>;

  /// The rows recorded so far.
  List<Map<String, Object?>> get rows => List.unmodifiable([
    if (_prefix case final String text) ...(jsonDecode(text) as List<Object?>).cast<Map<String, Object?>>(),
    ..._rows,
  ]);

  /// Whether a replay is being checked against recorded rows.
  bool get replaying => _expected != null;

  Map<String, Object?>? get _expectedRow {
    final List<Object?>? expected = _expected;
    if (expected == null || _rows.length >= expected.length) {
      return null;
    }
    return expected[_rows.length] as Map<String, Object?>;
  }

  Never _fail(Object? actual, [String path = 'row']) => throw JournalDivergence(_rows.length, path, _expectedRow, actual);

  void _write(Map<String, Object?> row) {
    if (_expected != null) {
      final String? diff = journalDifference(_expectedRow, row, 'row');
      if (diff != null) {
        _fail(row, diff);
      }
    }
    _rows.add(row);
  }

  /// Records a player or AI decision. During a replay, [BattleJournal.replay]
  /// writes the commands itself.
  void command(Map<String, Object?> json) => _write({'kind': 'command', ...json});

  /// Records the events of [engine] encoded by [encode], and the changes of
  /// [snapshot], a flat JSON view of the battle state, caused by each event.
  void attach<E>(
    ReactionEngine<E> engine, {
    required Map<String, Object?> Function(E event) encode,
    required Map<String, Object?> Function() snapshot,
  }) {
    _snapshot = snapshot;
    engine.observe((record) {
      final int? cause = record.cause;
      if (cause != null) {
        _changes(cause);
      }
      _last ??= snapshot();
      _write({'kind': 'event', 'id': record.id, 'cause': ?cause, ...encode(record.event)});
    });
    engine.onSettled((record) => _changes(record.id));
  }

  void _changes(int cause) {
    final Map<String, Object?> Function()? snapshot = _snapshot;
    final Map<String, Object?>? before = _last;
    if (snapshot == null || before == null) {
      return;
    }
    final Map<String, Object?> after = snapshot();
    for (final String key in {...before.keys, ...after.keys}) {
      final Object? left = before[key];
      final Object? right = after[key];
      // Flat snapshots overwhelmingly contain unchanged counters or IDs.
      // Keep JSON semantics for nested objects, custom encoders and 1 vs 1.0.
      if ((left is int && right is int || left is String && right is String || left is bool && right is bool || left == null && right == null)
          ? left == right
          : jsonEncode(left) == jsonEncode(right)) {
        continue;
      }
      _write({
        'kind': 'change',
        'cause': cause,
        'field': key,
        'before': before[key],
        'after': after[key],
      });
    }
    _last = after;
  }

  /// A full copy of the state, for example at the end of each turn.
  void checkpoint(int turn, Map<String, Object?> state) => _write({'kind': 'state', 'turn': turn, 'state': _copy(state)});

  /// A random source whose draws are part of the stream. Pass [source]
  /// when recording. During a replay the recorded values are returned and
  /// any different request fails immediately.
  Random random([Random? source]) => causalRandom(source: source);

  /// Link each draw to the event that requested it, including nested reactions.
  Random causalRandom({Random? source, int? Function()? cause}) => _JournalRandom(this, replaying ? null : source ?? Random(), cause);

  /// The journal, for a file or a bug report.
  Map<String, Object?> toJson() => _copy({'version': 1, 'initial': _initial, 'rows': rows}) as Map<String, Object?>;

  /// Rebuilds a battle from [data]: [setup] creates it from the initial
  /// description, then [execute] runs each recorded command.
  static BattleJournal replay(
    Map<Object?, Object?> data, {
    required void Function(BattleJournal journal) setup,
    required void Function(Map<String, Object?> command) execute,
    bool executeRecordsCommand = false,
  }) {
    if (data['version'] != 1 || data['initial'] is! Map || data['rows'] is! List) {
      throw const FormatException('Unsupported battle journal');
    }
    final input = _copy(data) as Map<String, Object?>;
    final expected = input['rows'] as List<Object?>;
    if (expected.any((row) => row is! Map)) {
      throw const FormatException('Invalid battle row');
    }
    final journal = BattleJournal._replay(input['initial'] as Map<String, Object?>, expected);
    setup(journal);
    while (journal._rows.length < expected.length) {
      final row = Map<String, Object?>.from(journal._expectedRow!);
      if (row['kind'] != 'command') {
        journal._fail('command');
      }
      final int before = journal._rows.length;
      if (!executeRecordsCommand) {
        journal._rows.add(row);
      }
      execute(row);
      if (journal._rows.length == before) {
        journal._fail('Unrecorded command');
      }
    }
    return journal;
  }
}

final class _JournalRandom implements Random {
  _JournalRandom(this._journal, this._source, this._cause);
  final int? Function()? _cause;
  final BattleJournal _journal;
  final Random? _source;

  T _draw<T extends Object>(String op, int? bound, T Function(Random) draw) {
    final Random? source = _source;
    final request = <String, Object?>{'kind': 'draw', 'op': op, 'bound': ?bound, 'cause': ?_cause?.call()};
    final Object? value = source == null ? (_journal._expectedRow?['value']) : draw(source);
    if (value is! T || value is int && (value < 0 || value >= bound!) || value is double && !(value >= 0 && value < 1)) {
      _journal._fail({...request, 'value': value});
    }
    _journal._write({...request, 'value': value});
    return value;
  }

  @override
  int nextInt(int max) => _draw('int', max, (r) => r.nextInt(max));
  @override
  bool nextBool() => _draw('bool', null, (r) => r.nextBool());
  @override
  double nextDouble() => _draw('double', null, (r) => r.nextDouble());
}
