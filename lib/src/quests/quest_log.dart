/// A step is selected when the preceding objective is completed. Its
/// condition is not re-evaluated on restore or part way through a counter.
class QuestStep<C> {
  /// Declare an objective, its required count and optional branch condition.
  QuestStep(this.id, {this.target = 1, this.when}) {
    if (id.isEmpty || target <= 0) {
      throw ArgumentError('Invalid objective');
    }
  }

  /// Stable objective key within the quest.
  final String id;

  /// Count required before moving to the next eligible step.
  final int target;

  /// Tested once when deciding whether to enter this objective.
  final bool Function(C)? when;
}

/// An ordered quest definition parameterized by game context and reward.
class Quest<C, R> {
  /// Define the quest and the IDs of any prerequisite quests.
  Quest(
    this.id, {
    required Iterable<QuestStep<C>> steps,
    required this.reward,
    Iterable<String> requires = const [],
    this.when,
  }) : steps = List.unmodifiable(steps),
       requires = Set.unmodifiable(requires) {
    if (id.isEmpty || this.steps.isEmpty || this.steps.map((s) => s.id).toSet().length != this.steps.length) {
      throw ArgumentError('Quest IDs and objectives must be unambiguous');
    }
  }

  /// Stable identifier used in saves.
  final String id;

  /// Quests whose rewards must already have been claimed.
  final Set<String> requires;

  /// Ordered objectives with unique keys.
  final List<QuestStep<C>> steps;

  /// Additional availability test before starting the quest.
  final bool Function(C)? when;

  /// Payload passed to the game's grant callback.
  final R reward;
}

/// Current position in the quest lifecycle.
enum QuestStatus {
  /// Prerequisites or initial conditions are not met.
  locked,

  /// Ready for the player to start.
  available,

  /// An objective is in progress.
  active,

  /// All objectives are complete and the reward awaits collection.
  ready,

  /// The reward has been granted.
  completed,
}

/// Persisted objective ID, partial counter and reward flag.
typedef QuestProgress = ({String? step, int count, bool claimed});

/// A quest unlocks successors only after its reward is accepted. A refused
/// reward remains claimable, e.g. after making space in a full inventory.
class QuestLog<C, R> {
  /// Index the quests and reject missing or cyclic dependencies.
  QuestLog(Iterable<Quest<C, R>> quests) {
    for (final Quest<C, R> quest in quests) {
      if (_quests.containsKey(quest.id)) {
        throw ArgumentError('Duplicate quest ${quest.id}');
      }
      _quests[quest.id] = quest;
    }
    final visited = <String>{};
    final visiting = <String>{};
    void visit(String id) {
      if (visited.contains(id)) {
        return;
      }
      if (!visiting.add(id)) {
        throw ArgumentError('Quest cycle at $id');
      }
      _quest(id).requires.forEach(visit);
      visiting.remove(id);
      visited.add(id);
    }

    _quests.keys.forEach(visit);
  }

  final _quests = <String, Quest<C, R>>{};
  final _progress = <String, QuestProgress>{};
  final _claiming = <String>{};
  Quest<C, R> _quest(String id) => _quests[id] ?? (throw ArgumentError('Unknown quest $id'));

  /// Saved state for a quest, or null if it has never started.
  QuestProgress? operator [](String id) => _progress[id];

  /// Compute availability and current progress for the supplied context.
  QuestStatus status(String id, C context) {
    final Quest<C, R> quest = _quest(id);
    final QuestProgress? entry = _progress[id];
    if (entry != null) {
      if (entry.claimed) {
        return QuestStatus.completed;
      }
      return entry.step == null ? QuestStatus.ready : QuestStatus.active;
    }
    return quest.requires.every((q) => _progress[q]?.claimed == true) && (quest.when?.call(context) ?? true) ? QuestStatus.available : QuestStatus.locked;
  }

  /// Begin an available quest and select its first applicable objective.
  bool start(String id, C context) {
    if (status(id, context) != QuestStatus.available) {
      return false;
    }
    _advance(_quest(id), 0, context);
    return true;
  }

  void _advance(Quest<C, R> quest, int index, C context) {
    final QuestStep<C>? step = quest.steps.skip(index).where((s) => s.when?.call(context) ?? true).firstOrNull;
    _progress[quest.id] = (step: step?.id, count: 0, claimed: false);
  }

  /// Increment the active objective, ignoring unrelated events.
  bool record(String id, String objective, C context, {int amount = 1}) {
    if (amount <= 0) {
      throw RangeError.value(amount);
    }
    final Quest<C, R> quest = _quest(id);
    final QuestProgress? entry = _progress[id];
    if (entry == null || entry.step != objective) {
      return false;
    }
    final int index = quest.steps.indexWhere((s) => s.id == objective);
    final int count = entry.count + amount;
    if (count >= quest.steps[index].target) {
      _advance(quest, index + 1, context);
    } else {
      _progress[id] = (step: objective, count: count, claimed: false);
    }
    return true;
  }

  /// [grant] should commit the whole reward atomically and return success.
  bool claim(String id, bool Function(R) grant) {
    final Quest<C, R> quest = _quest(id);
    final QuestProgress? entry = _progress[id];
    if (entry == null || entry.step != null || entry.claimed || !_claiming.add(id)) {
      return false;
    }
    try {
      if (!grant(quest.reward)) {
        return false;
      }
      _progress[id] = (step: null, count: 0, claimed: true);
      return true;
    } finally {
      _claiming.remove(id);
    }
  }

  /// Encode only started quests using stable quest and step IDs.
  Map<String, Object?> toJson() => {
    for (final MapEntry<String, QuestProgress> e in _progress.entries) e.key: {'step': e.value.step, 'count': e.value.count, 'claimed': e.value.claimed},
  };

  /// Decode in isolation, using stable objective IDs instead of list positions.
  void restore(Object? data) {
    if (_claiming.isNotEmpty) {
      throw StateError('Cannot restore during a claim');
    }
    if (data is! Map) {
      throw const FormatException('Expected quest map');
    }
    final entries = <String, QuestProgress>{};
    for (final MapEntry<Object?, Object?> e in data.entries) {
      final Quest<C, R>? quest = _quests[e.key];
      final Object? raw = e.value;
      if (quest == null || raw is! Map || !raw.containsKey('step')) {
        throw const FormatException('Invalid quest');
      }
      final Object? step = raw['step'];
      final Object? count = raw['count'];
      final Object? claimed = raw['claimed'];
      if (count is! int || count < 0 || claimed is! bool || (step != null && step is! String)) {
        throw const FormatException('Invalid quest counters');
      }
      final QuestStep<C>? goal = quest.steps.where((s) => s.id == step).firstOrNull;
      if (step == null ? count != 0 : (claimed || goal == null || count >= goal.target)) {
        throw const FormatException('Inconsistent quest progress');
      }
      entries[quest.id] = (step: step as String?, count: count, claimed: claimed);
    }
    for (final String id in entries.keys) {
      if (!_quest(id).requires.every((key) => entries[key]?.claimed == true)) {
        throw const FormatException('Missing prerequisite');
      }
    }
    _progress
      ..clear()
      ..addAll(entries);
  }
}
