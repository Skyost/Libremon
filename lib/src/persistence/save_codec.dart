import 'dart:async';
import 'dart:convert';

/// Versioned JSON envelope. Domain validation happens while loading a game.
class SaveCodec {
  /// Saves at [version].
  const SaveCodec(this.version, {this.migrations = const {}, this.validators = const {}});

  /// Upgrade from each source version to the next version, one step at a time.
  final Map<int, Map<String, dynamic> Function(Map<String, dynamic>)> migrations;

  /// Domain validators see the complete, migrated JSON before publication.
  final Map<String, void Function(Map<String, dynamic>)> validators;

  /// The version written in every save.
  final int version;

  /// The save as JSON, with its version.
  String encode(Map<String, Object?> data) {
    if (data.containsKey('version')) {
      throw ArgumentError('Reserved field: version');
    }
    final String encoded = jsonEncode({'version': version, ...data});
    if (validators.isNotEmpty) {
      decode(encoded);
    }
    return encoded;
  }

  /// The data of a save, checking its version.
  Map<String, dynamic> decode(String source) {
    final Object? data = jsonDecode(source);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid save');
    }
    final Object? stored = data['version'];
    if (stored is! int || stored > version) {
      throw const FormatException('Unknown save version');
    }
    Map<String, dynamic> current = data;
    for (int n = stored; n < version; n++) {
      final Map<String, dynamic> Function(Map<String, dynamic>)? upgrade = migrations[n];
      if (upgrade == null) {
        throw const FormatException('Unknown save version');
      }
      current = {...upgrade(current), 'version': n + 1};
    }
    for (final MapEntry<String, void Function(Map<String, dynamic>)> entry in validators.entries) {
      try {
        entry.value(current);
      } on FormatException catch (error) {
        throw FormatException('${entry.key}: ${error.message}');
      }
    }
    return current;
  }
}

/// One in-memory slot. Import validates in isolation and never writes to the
/// backing store. Only an explicit commit publishes a new save.
class SaveSlot {
  /// A save slot written through [write].
  SaveSlot(this.codec, {this.write});

  /// How saves are encoded.
  final SaveCodec codec;

  /// Writes the save, for example to a file.
  final void Function(String)? write;

  /// The save as last written or loaded.
  String? raw;

  /// Whether the last save loaded was unreadable.
  bool invalid = false;

  /// Tries the primary save first. Neither candidate is written on recovery.
  bool recover(String? primary, String? backup, void Function(String) validate) {
    if (primary != null) {
      try {
        accept(primary, validate);
        return false;
      } catch (_) {
        if (backup == null) {
          rethrow;
        }
      }
    }
    if (backup == null) {
      return false;
    }
    accept(backup, validate);
    return true;
  }

  /// Encodes and writes [data].
  void commit(Map<String, Object?> data) {
    final String encoded = codec.encode(data);
    raw = encoded;
    invalid = false;
    write?.call(encoded);
  }

  /// Loads [candidate] if [validate] accepts it, or marks the slot invalid.
  void accept(String candidate, void Function(String) validate) {
    try {
      validate(candidate);
    } catch (_) {
      invalid = true;
      rethrow;
    }
    raw = candidate;
    invalid = false;
  }
}

/// Serialize writes so that a slow backup can never overwrite a later one.
/// Seed [verified] with the value accepted by the application's load checks.
class SaveArchive {
  /// Create a write queue for one primary location and one recovery copy.
  SaveArchive(this.writePrimary, this.writeBackup, {this.verified});

  /// Persist the new save.
  final Future<void> Function(String) writePrimary;

  /// Persist the previous good save.
  final Future<void> Function(String) writeBackup;

  /// Most recent loaded or successfully written save.
  String? verified;
  Future<void> _tail = Future.value();

  /// Commit after pending writes, preserving the previous save on errors.
  Future<void> store(String data) {
    final Future<void> task = _tail.then((_) async {
      final String? previous = verified;
      if (previous != null && previous != data) {
        await writeBackup(previous);
      }
      await writePrimary(data);
      verified = data;
    });
    _tail = task.catchError((Object _) {});
    return task;
  }
}

/// A save kept under two keys of a key-value store, such as shared
/// preferences: the primary save and a backup of the previous good one.
///
/// [load] falls back to the backup when the primary is unreadable or
/// fails validation, and [save] keeps writes in order through a
/// [SaveArchive], so a slow write never overwrites a later save.
class SaveStore {
  /// A store for saves encoded by [codec], read with [read] and written
  /// with [write] under [key] and `$key.backup`.
  SaveStore(this.codec, {required this.key, required this.read, required this.write, this.onError}) {
    archive = SaveArchive((data) => write(key, data), (data) => write(backupKey, data));
    slot = SaveSlot(codec, write: (data) => unawaited(archive.store(data).catchError((Object error) => onError?.call(error))));
  }

  /// How saves are encoded.
  final SaveCodec codec;

  /// The key of the primary save.
  final String key;

  /// The key of the backup.
  String get backupKey => '$key.backup';

  /// Reads a key, or null if absent.
  final String? Function(String key) read;

  /// Writes a key, failing if the store refuses.
  final Future<void> Function(String key, String data) write;

  /// Called when a queued write fails. The previous save stays intact.
  final void Function(Object error)? onError;

  /// The write queue.
  late final SaveArchive archive;

  /// The slot holding the accepted save.
  late final SaveSlot slot;

  /// Whether the last [load] fell back to the backup.
  bool recovered = false;

  /// Whether a readable save exists.
  bool get hasSave => slot.raw != null;

  /// Whether the last [load] found only unreadable saves.
  bool get invalid => slot.invalid;

  /// Loads and decodes the best save, or returns null if there is none
  /// or none is readable. [validate], if given, rejects a decoded save, for
  /// example by restoring it into a scratch game: throw to reject it.
  Map<String, dynamic>? load([void Function(Map<String, dynamic> data)? validate]) {
    recovered = false;
    Map<String, dynamic>? data;
    try {
      recovered = slot.recover(read(key), read(backupKey), (candidate) {
        final Map<String, dynamic> decoded = codec.decode(candidate);
        validate?.call(decoded);
        data = decoded;
      });
    } on Object catch (error) {
      onError?.call(error);
      return null;
    }
    archive.verified = slot.raw;
    return data;
  }

  /// Encodes and writes [data], moving the previous save to the backup.
  void save(Map<String, Object?> data) => slot.commit(data);
}
