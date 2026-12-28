import 'dart:convert';

import 'package:libremon/src/dialogue/typography.dart';

/// The plural categories of the Unicode CLDR.
enum PluralCategory {
  /// Zero, in languages that set it apart.
  zero,

  /// One, and in French also zero.
  one,

  /// Two, in languages that set it apart.
  two,

  /// A few, in Slavic languages for example.
  few,

  /// Many.
  many,

  /// Everything else, and the fallback of every rule.
  other,
}

/// Chooses the plural category of a count.
typedef PluralRule = PluralCategory Function(num count);

/// Plural rules for some common languages, by language code. Add your own
/// with [Localizer.pluralRules]. Languages without a rule use English.
final Map<String, PluralRule> defaultPluralRules = {
  'en': (n) => n == 1 ? PluralCategory.one : PluralCategory.other,
  'de': (n) => n == 1 ? PluralCategory.one : PluralCategory.other,
  'es': (n) => n == 1 ? PluralCategory.one : PluralCategory.other,
  'it': (n) => n == 1 ? PluralCategory.one : PluralCategory.other,
  'fr': (n) => n.abs() < 2 ? PluralCategory.one : PluralCategory.other,
  'pt': (n) => n.abs() < 2 ? PluralCategory.one : PluralCategory.other,
  'ja': (_) => PluralCategory.other,
  'zh': (_) => PluralCategory.other,
  'ko': (_) => PluralCategory.other,
  'ru': _slavic,
  'uk': _slavic,
  'pl': (n) {
    if (n == 1) {
      return PluralCategory.one;
    }
    final (num ten, num hundred) = (n % 10, n % 100);
    return n == n.truncate() && ten >= 2 && ten <= 4 && (hundred < 12 || hundred > 14) ? PluralCategory.few : PluralCategory.many;
  },
};

PluralCategory _slavic(num n) {
  if (n != n.truncate()) {
    return PluralCategory.other;
  }
  final (num ten, num hundred) = (n % 10, n % 100);
  if (ten == 1 && hundred != 11) {
    return PluralCategory.one;
  }
  if (ten >= 2 && ten <= 4 && (hundred < 12 || hundred > 14)) {
    return PluralCategory.few;
  }
  return PluralCategory.many;
}

/// An error in the syntax of a message.
class MessageFormatException extends FormatException {
  /// Reports [message] at [offset] in [source].
  const MessageFormatException(super.message, String super.source, int super.offset);
}

/// A message with placeholders, a small subset of the ICU message format:
///
/// * `{name}` inserts an argument;
/// * `{count, plural, =0 {none} one {# coin} other {# coins}}` chooses by
///   count, `#` being the count;
/// * `{gender, select, female {her} male {his} other {their}}` chooses by
///   value, enums by their name;
/// * `{{` and `}}` are literal braces.
///
/// Branches can nest any of these.
class Message {
  /// Parses [source]. Throws a [MessageFormatException] on a syntax error.
  Message.parse(this.source) : _parts = _Parser(source).parse();

  /// The original text.
  final String source;
  final List<_Part> _parts;

  /// The names of the arguments the message uses.
  Set<String> get arguments => {for (final p in _parts) ...p.arguments};

  /// Fills in the message. A missing argument shows as `{name}`.
  String format(Map<String, Object?> args, {PluralRule? plural}) {
    final out = StringBuffer();
    for (final _Part p in _parts) {
      p.write(out, args, plural ?? defaultPluralRules['en']!, null);
    }
    return out.toString();
  }
}

sealed class _Part {
  Iterable<String> get arguments;
  void write(StringBuffer out, Map<String, Object?> args, PluralRule plural, num? count);
}

class _Text extends _Part {
  _Text(this.text);
  final String text;
  @override
  Iterable<String> get arguments => const [];
  @override
  void write(StringBuffer out, Map<String, Object?> args, PluralRule plural, num? count) => out.write(text);
}

class _Count extends _Part {
  @override
  Iterable<String> get arguments => const [];
  @override
  void write(StringBuffer out, Map<String, Object?> args, PluralRule plural, num? count) => out.write(count == null ? '#' : _number(count));
}

String _number(Object value) => value is double && value == value.truncate() ? value.toInt().toString() : value.toString();

class _Argument extends _Part {
  _Argument(this.name);
  final String name;
  @override
  Iterable<String> get arguments => [name];
  @override
  void write(StringBuffer out, Map<String, Object?> args, PluralRule plural, num? count) {
    final Object? value = args[name];
    out.write(
      switch (value) {
        null when !args.containsKey(name) => '{$name}',
        final Enum e => e.name,
        final num n => _number(n),
        _ => '$value',
      },
    );
  }
}

class _Choice extends _Part {
  _Choice(this.name, this.plural, this.branches);
  final String name;
  final bool plural;
  final Map<String, List<_Part>> branches;
  @override
  Iterable<String> get arguments => [
    name,
    for (final b in branches.values)
      for (final p in b) ...p.arguments,
  ];
  @override
  void write(StringBuffer out, Map<String, Object?> args, PluralRule rule, num? count) {
    final Object? value = args[name];
    List<_Part>? branch;
    num? inner = count;
    if (plural) {
      final num n = value is num ? value : num.tryParse('$value') ?? 0;
      inner = n;
      branch = branches['=${_number(n)}'] ?? branches[rule(n).name];
    } else {
      branch = branches[value is Enum ? value.name : '$value'];
    }
    branch ??= branches['other'];
    if (branch == null) {
      return;
    }
    for (final _Part p in branch) {
      p.write(out, args, rule, inner);
    }
  }
}

class _Parser {
  _Parser(this.source);
  final String source;
  int i = 0;

  Never fail(String message) => throw MessageFormatException(message, source, i);

  List<_Part> parse() {
    final List<_Part> parts = _sequence(nested: false);
    if (i < source.length) {
      fail('Unexpected "}"');
    }
    return parts;
  }

  List<_Part> _sequence({required bool nested, bool counting = false}) {
    final parts = <_Part>[];
    final text = StringBuffer();
    void flush() {
      if (text.isNotEmpty) {
        parts.add(_Text(text.toString()));
        text.clear();
      }
    }

    while (i < source.length) {
      final String c = source[i];
      if (c == '{' && source.startsWith('{{', i)) {
        text.write('{');
        i += 2;
      } else if (c == '}' && source.startsWith('}}', i) && !nested) {
        text.write('}');
        i += 2;
      } else if (c == '}') {
        break;
      } else if (c == '{') {
        flush();
        i++;
        parts.add(_placeholder());
      } else if (c == '#' && counting) {
        flush();
        parts.add(_Count());
        i++;
      } else {
        text.write(c);
        i++;
      }
    }
    flush();
    return parts;
  }

  String _word() {
    _space();
    final int start = i;
    while (i < source.length && !' \t\n,{}'.contains(source[i])) {
      i++;
    }
    if (start == i) {
      fail('Expected a name');
    }
    return source.substring(start, i);
  }

  void _space() {
    while (i < source.length && ' \t\n'.contains(source[i])) {
      i++;
    }
  }

  void _expect(String c) {
    _space();
    if (i >= source.length || source[i] != c) {
      fail('Expected "$c"');
    }
    i++;
  }

  _Part _placeholder() {
    final String name = _word();
    _space();
    if (i < source.length && source[i] == '}') {
      i++;
      return _Argument(name);
    }
    _expect(',');
    final String kind = _word();
    if (kind != 'plural' && kind != 'select') {
      fail('Unknown placeholder type "$kind"');
    }
    _expect(',');
    final branches = <String, List<_Part>>{};
    while (true) {
      _space();
      if (i < source.length && source[i] == '}') {
        i++;
        break;
      }
      final String key = _word();
      _expect('{');
      branches[key] = _sequence(nested: true, counting: kind == 'plural');
      _expect('}');
    }
    if (!branches.containsKey('other')) {
      fail('"$name" needs an "other" branch');
    }
    return _Choice(name, kind == 'plural', branches);
  }
}

/// The messages of one language. A value is a message or a list of
/// messages, for dialogue spanning several pages.
class Catalog {
  /// The messages of [locale], such as `fr` or `pt-BR`.
  Catalog(this.locale, Map<String, Object> messages) : _messages = messages;

  /// Reads a JSON object. Nested objects become keys joined with dots:
  /// `{"keeper": {"hello": "…"}}` defines `keeper.hello`.
  factory Catalog.fromJson(String locale, String json) {
    final flat = <String, Object>{};
    void visit(String prefix, Object? value) {
      switch (value) {
        case final String s:
          flat[prefix] = s;
        case final List<Object?> l:
          flat[prefix] = [for (final e in l) '$e'];
        case final Map<String, Object?> m:
          for (final MapEntry(:key, :value) in m.entries) {
            if (!key.startsWith('@')) {
              visit(prefix.isEmpty ? key : '$prefix.$key', value);
            }
          }
        default:
          throw FormatException('Unsupported value for "$prefix" in $locale');
      }
    }

    visit('', jsonDecode(json));
    return Catalog(locale, flat);
  }

  /// The language tag.
  final String locale;
  final Map<String, Object> _messages;
  final _parsed = <String, Message>{};

  /// The keys of every message.
  Iterable<String> get keys => _messages.keys;

  /// Whether the catalog defines [key].
  bool contains(String key) => _messages.containsKey(key);

  /// The pages of [key], or null when absent.
  List<Message>? pages(String key) => switch (_messages[key]) {
    final String s => [_parse(s)],
    final List<String> l => [for (final s in l) _parse(s)],
    _ => null,
  };

  Message _parse(String s) => _parsed[s] ??= Message.parse(s);

  /// Parses every message, returning the keys with syntax errors.
  Map<String, MessageFormatException> validate() {
    final errors = <String, MessageFormatException>{};
    for (final String key in keys) {
      try {
        pages(key);
      } on MessageFormatException catch (e) {
        errors[key] = e;
      }
    }
    return errors;
  }
}

/// Finds and formats messages in the current language.
///
/// A key missing from the current language is looked up in its base
/// language (`fr` for `fr-CA`), then in the [fallback]. Messages for French
/// go through [frenchSpacing] unless told otherwise with [finishers].
class Localizer {
  /// Uses [catalogs], starting with [locale].
  Localizer(Iterable<Catalog> catalogs, {required String locale, this.fallback = 'en', Map<String, PluralRule>? pluralRules, Map<String, String Function(String)>? finishers, this.onMissing})
    : _locale = locale,
      _catalogs = {for (final c in catalogs) c.locale: c},
      pluralRules = {...defaultPluralRules, ...?pluralRules},
      finishers = finishers ?? {'fr': frenchSpacing};

  final Map<String, Catalog> _catalogs;

  /// The plural rules, by language code.
  final Map<String, PluralRule> pluralRules;

  /// Final touches by language code, such as typographic spaces.
  final Map<String, String Function(String)> finishers;

  /// The language used when a message is missing.
  final String fallback;

  /// Called with a key found in no catalog. Returns the text to show,
  /// by default the key in brackets.
  final String Function(String key, String locale)? onMissing;

  /// The current language.
  String get locale => _locale;
  set locale(String value) {
    if (value != _locale) {
      _locale = value;
      _fallbackChain = null;
    }
  }

  String _locale;
  List<String>? _fallbackChain;
  static final _separator = RegExp('[-_]');

  /// The languages available.
  Iterable<String> get locales => _catalogs.keys;

  /// Adds or replaces the catalog of a language.
  void add(Catalog catalog) => _catalogs[catalog.locale] = catalog;

  List<String> get _chain => _fallbackChain ??= {
    locale,
    locale.split(_separator).first,
    fallback,
    fallback.split(_separator).first,
  }.toList(growable: false);

  /// Whether some language in use defines [key].
  bool has(String key) => _chain.any((l) => _catalogs[l]?.contains(key) ?? false);

  /// The pages of [key] with [args] filled in.
  List<String> pages(String key, [Map<String, Object?> args = const {}]) {
    for (final String l in _chain) {
      final List<Message>? found = _catalogs[l]?.pages(key);
      if (found == null) {
        continue;
      }
      final String code = l.split(_separator).first;
      final PluralCategory Function(num count) rule = pluralRules[l] ?? pluralRules[code] ?? defaultPluralRules['en']!;
      final String Function(String) finish = finishers[l] ?? finishers[code] ?? _same;
      return [for (final m in found) finish(m.format(args, plural: rule))];
    }
    return [onMissing?.call(key, locale) ?? '[$key]'];
  }

  /// The message [key] with [args] filled in. Pages are joined by a blank
  /// line.
  String text(String key, [Map<String, Object?> args = const {}]) => pages(key, args).join('\n\n');

  /// Shorthand for [text].
  String call(String key, [Map<String, Object?> args = const {}]) => text(key, args);

  /// Keys of the fallback language missing from [locale], for translators.
  List<String> missing(String locale) {
    final Catalog? reference = _catalogs[fallback];
    final Catalog? target = _catalogs[locale];
    if (reference == null) {
      return const [];
    }
    return [
      for (final k in reference.keys)
        if (!(target?.contains(k) ?? false)) k,
    ];
  }
}

String _same(String s) => s;
