import 'dart:math';

import 'package:libremon/src/progression/evolution.dart';

/// When a contact message can be delivered.
enum MessageTrigger {
  /// When the player calls the contact.
  outgoing,

  /// When the contact calls the player, unprompted.
  incoming,
}

/// One message a contact can send or answer with. Rules of a contact are
/// tried in order; the first whose [condition] holds and whose [chance]
/// roll succeeds is delivered.
class ContactMessage<C> {
  /// A message identified by [id], such as a dialogue key.
  const ContactMessage(this.id, {this.trigger = MessageTrigger.outgoing, this.condition, this.chance = 1, this.once = false, this.hours});

  /// Identifies the message, for example a dialogue key.
  final String id;

  /// Whether the player or the contact calls.
  final MessageTrigger trigger;

  /// Must hold for the message to be delivered.
  final Condition<C>? condition;

  /// Probability, from 0 to 1.
  final double chance;

  /// Whether it is delivered at most once per save.
  final bool once;

  /// Hours of the day when it can be delivered, as `(from, to)`, wrapping
  /// past midnight when `from > to`. Null for any time.
  final (double, double)? hours;

  bool _awake(double hour) {
    final (double, double)? h = hours;
    if (h == null) {
      return true;
    }
    return h.$1 <= h.$2 ? hour >= h.$1 && hour < h.$2 : hour >= h.$1 || hour < h.$2;
  }
}

/// Someone the player can call or be called by, with their messages and a
/// [reply] when nothing else applies.
class Contact<C> {
  /// A contact [id] with its [messages].
  const Contact(this.id, this.messages, {required this.reply, this.cooldown = 600});

  /// Identifies the contact.
  final String id;

  /// Its messages, tried in order.
  final List<ContactMessage<C>> messages;

  /// What it says when no message applies.
  final String reply;

  /// Seconds of play before the same contact calls again.
  final double cooldown;
}

/// A delivered message.
typedef Delivery = ({String contact, String message, MessageTrigger trigger});

/// Phone calls, letters, radio messages or any other messages from people
/// the player met, chosen by conditions and chance.
///
/// It keeps which contacts the player knows, which one-time messages were
/// delivered and when each contact last called. It has its own random
/// generator, saved with it, so messages never shift encounters or battles
/// and a reloaded save makes the same draws.
class ContactBook<C> {
  /// Contacts from [directory]. Incoming messages are tried every
  /// [interval] seconds of play.
  ContactBook(Iterable<Contact<C>> directory, {this.interval = 120, int seed = 0}) : directory = {for (final c in directory) c.id: c}, _seed = seed, _random = Random(seed);

  /// Every contact, by id.
  final Map<String, Contact<C>> directory;

  /// Seconds of play between two tries of an incoming call.
  final double interval;
  int _seed;
  Random _random;
  int _draws = 0;

  /// Contacts the player can reach, in the order they were met.
  final known = <String>[];
  final _delivered = <String>{};
  final _lastCall = <String, double>{};
  double _clock = 0;
  double _waited = 0;

  /// Seconds of play counted by [tick].
  double get clock => _clock;

  /// Adds a contact, if not known yet.
  void meet(String id) {
    if (!directory.containsKey(id)) {
      throw ArgumentError('Unknown contact $id');
    }
    if (!known.contains(id)) {
      known.add(id);
    }
  }

  /// Removes a contact from those the player can reach.
  void forget(String id) => known.remove(id);

  /// Whether the one-time message [message] of [contact] was delivered.
  bool delivered(String contact, String message) => _delivered.contains('$contact/$message');

  double _next() {
    _draws++;
    return _random.nextDouble();
  }

  /// Resolve an incoming or outgoing script without advancing the clock
  /// or falling back to a reply. An external event may supply its own
  /// [roll] to reproduce discrete draws from a saved event sequence.
  /// It is called for every eligible rule, even at a probability of one.
  Delivery? match(String id, MessageTrigger trigger, C context, {double hour = 12, bool Function(double chance)? roll}) {
    final Contact<C> contact = directory[id]!;
    for (final ContactMessage<C> m in contact.messages) {
      if (m.trigger != trigger || !m._awake(hour) || (m.once && delivered(contact.id, m.id))) {
        continue;
      }
      if (!(m.condition?.call(context) ?? true)) {
        continue;
      }
      if (roll != null ? !roll(m.chance) : m.chance < 1 && _next() >= m.chance) {
        continue;
      }
      if (m.once) {
        _delivered.add('${contact.id}/${m.id}');
      }
      return (contact: contact.id, message: m.id, trigger: trigger);
    }
    return null;
  }

  /// What [contact] says when the player calls: the first matching
  /// outgoing message, or their reply.
  Delivery call(String contact, C context, {double hour = 12}) {
    final Contact<C> c = directory[contact]!;
    return match(contact, MessageTrigger.outgoing, context, hour: hour) ?? (contact: contact, message: c.reply, trigger: MessageTrigger.outgoing);
  }

  /// Pick an available contact from the known contacts without starting a call.
  /// Avoid [previous] when there is another choice. An external scheduler
  /// may reproduce a saved event using a separate [random] stream.
  String? chooseCaller({String? previous, bool Function(String id)? eligible, Random? random}) {
    final List<String> ready = [
      for (final id in known)
        if (_clock - (_lastCall[id] ?? double.negativeInfinity) >= directory[id]!.cooldown && (eligible == null || eligible(id))) id,
    ];
    if (ready.isEmpty) {
      return null;
    }
    if (ready.length > 1 && previous != null) {
      ready.remove(previous);
    }
    return ready[random?.nextInt(ready.length) ?? (_next() * ready.length).floor()];
  }

  /// Advances play time by [dt] seconds. Every [interval], tries one known
  /// contact at random whose cooldown is over; returns their message, if
  /// any. [available] is false while the player cannot answer, in a battle
  /// or a cutscene: time still passes but nobody calls.
  Delivery? tick(double dt, C context, {double hour = 12, bool available = true}) {
    _clock += dt;
    _waited += dt;
    if (_waited < interval || !available) {
      return null;
    }
    _waited = 0;
    final String? id = chooseCaller();
    if (id == null) {
      return null;
    }
    final Delivery? found = match(id, MessageTrigger.incoming, context, hour: hour);
    if (found != null) {
      _lastCall[id] = _clock;
    }
    return found;
  }

  /// The state, for a save.
  Map<String, Object?> toJson() => {
    'known': List.of(known),
    'delivered': _delivered.toList()..sort(),
    'lastCall': Map.of(_lastCall),
    'clock': _clock,
    'waited': _waited,
    'seed': _seed,
    'draws': _draws,
  };

  /// Restores a book saved with [toJson], replaying the same number of
  /// draws so the next ones match.
  void load(Map<String, Object?> json) {
    known
      ..clear()
      ..addAll([
        for (final id in json['known'] as List<Object?>? ?? const [])
          if (directory.containsKey(id)) id! as String,
      ]);
    _delivered
      ..clear()
      ..addAll((json['delivered'] as List<Object?>? ?? const []).cast<String>());
    _lastCall
      ..clear()
      ..addAll({for (final MapEntry(:key, :value) in (json['lastCall'] as Map<String, Object?>? ?? const {}).entries) key: (value! as num).toDouble()});
    _clock = (json['clock'] as num? ?? 0).toDouble();
    _waited = (json['waited'] as num? ?? 0).toDouble();
    _seed = json['seed'] as int? ?? _seed;
    _random = Random(_seed);
    final int draws = json['draws'] as int? ?? 0;
    for (_draws = 0; _draws < draws; _draws++) {
      _random.nextDouble();
    }
  }
}
