import 'dart:async';

/// Batch loader with deduplication and least-recently-used eviction.
/// Visible keys remain pinned even when the working set exceeds either budget.
/// Keys represent independently disposable bundles, not individual handles.
class ResourcePool<K extends Object> {
  /// With [batchSize], share one queue across requests. Supply [nextFrame]
  /// to yield to the renderer between slices. Release must tolerate partial loads.
  ResourcePool({required this.capacity, required this.load, required this.release, this.onReady, this.maxBytes, this.bytesOf, this.batchSize, this.nextFrame, this.discardStale = false}) {
    if (capacity < 1 || (batchSize ?? 1) < 1 || (maxBytes ?? 0) < 0) {
      throw ArgumentError('Invalid cache limits');
    }
    if (maxBytes != null && bytesOf == null) {
      throw ArgumentError('Missing bundle size');
    }
  }

  /// Maximum number retained when the working set permits it.
  final int capacity;

  /// Optional soft limit for resident bytes.
  final int? maxBytes;

  /// Measure a completed bundle excluding externally owned resources.
  final int Function(K)? bytesOf;

  /// Maximum bundles in one slice. Omit for parallel, whole requests.
  final int? batchSize;

  /// Yield between slices. Defaults to the next event loop turn.
  final Future<void> Function()? nextFrame;

  /// Cancel pending keys absent from the newest request.
  final bool discardStale;

  /// Load a set of keys exactly once while pending.
  final Future<void> Function(List<K>) load;

  /// Drop a bundle and any associated external cache entries.
  final void Function(K) release;

  /// Notify the renderer once per completed batch.
  final void Function()? onReady;
  final _resident = <K>{};
  final _sizes = <K, int>{};
  final _pending = <K, Completer<void>>{};
  final _queue = <K>{};
  final _cancelled = <K>{};
  Set<K> _visible = {};
  bool _closed = false;
  bool _draining = false;
  int _bytes = 0;

  /// Total measured resident bytes.
  int get residentBytes => _bytes;

  /// Whether any inactive bundle is over budget.
  bool get needsTrim => (_resident.length > capacity || _bytes > (maxBytes ?? _bytes)) && _resident.any((k) => !_visible.contains(k));

  /// Whether the bundle is fully loaded.
  bool ready(K key) => _resident.contains(key);

  /// Register assets acquired during startup.
  void seed(Iterable<K> keys) {
    if (_closed) {
      throw StateError('Closed pool');
    }
    for (final K key in keys) {
      if (_resident.contains(key)) {
        continue;
      }
      final int size = bytesOf?.call(key) ?? 0;
      if (size < 0) {
        throw RangeError.value(size);
      }
      _resident.add(key);
      if (bytesOf != null) {
        _sizes[key] = size;
      }
      _bytes += size;
    }
  }

  /// Drop queued loads. Running IO is allowed to finish, then released
  /// without notification unless the same key is requested again first.
  void cancelWhere(bool Function(K key) test) {
    for (final K key in _pending.keys.where(test).toList()) {
      if (_queue.remove(key)) {
        _pending.remove(key)!.complete();
      } else {
        _cancelled.add(key);
      }
    }
  }

  /// Visible keys always lead. Higher [priority] wins within each group,
  /// preserving caller order for ties. Known sizes constrain speculative loads.
  Future<void> sync(Iterable<K> visible, {Iterable<K>? ahead, int Function(K)? priority}) {
    if (_closed) {
      throw StateError('Closed pool');
    }
    Iterable<K> ordered(Iterable<K> keys) {
      if (priority == null) {
        return keys;
      }
      final List<(int, K)> sorted = keys.indexed.toList()
        ..sort((a, b) {
          final int d = priority(b.$2).compareTo(priority(a.$2));
          return d == 0 ? a.$1.compareTo(b.$1) : d;
        });
      return sorted.map((e) => e.$2);
    }

    _visible = ordered(visible).toSet();
    final Set<K> keys = {..._visible};
    if (ahead != null && keys.length < capacity) {
      int reserved = keys.fold(0, (total, k) => total + (_sizes[k] ?? 0));
      for (final K key in ordered(ahead)) {
        if (keys.contains(key)) {
          continue;
        }
        final int cost = _sizes[key] ?? 0;
        if (maxBytes != null && (reserved >= maxBytes! || reserved + cost > maxBytes!)) {
          continue;
        }
        reserved += cost;
        keys.add(key);
        if (keys.length >= capacity) {
          break;
        }
      }
    }
    if (discardStale) {
      cancelWhere((key) => !keys.contains(key));
    }
    final batch = <K>[];
    final waiting = <Future<void>>[];
    for (final K key in keys) {
      if (_resident.remove(key)) {
        _resident.add(key);
        continue;
      }
      _cancelled.remove(key);
      if (!_pending.containsKey(key)) {
        _pending[key] = Completer<void>();
        _queue.add(key);
        batch.add(key);
      }
      waiting.add(_pending[key]!.future);
    }
    if (batchSize != null) {
      final Set<K> order = {...keys.where(_queue.contains), ..._queue};
      _queue
        ..clear()
        ..addAll(order);
      if (!_draining && _queue.isNotEmpty) {
        _draining = true;
        unawaited(Future<void>.microtask(_drain));
      }
    } else if (batch.isNotEmpty) {
      unawaited(Future<void>.microtask(() => _fetch(batch)));
    }
    return Future.wait(waiting).then((_) {});
  }

  Future<void> _drain() async {
    try {
      while (_queue.isNotEmpty) {
        await _fetch(_queue.take(batchSize!).toList());
        if (!_closed && _queue.isNotEmpty) {
          await (nextFrame?.call() ?? Future<void>.delayed(Duration.zero));
        }
      }
    } catch (error, stack) {
      for (final K key in _queue) {
        _pending.remove(key)!.completeError(error, stack);
      }
      _queue.clear();
    } finally {
      _draining = false;
    }
  }

  Future<void> _fetch(List<K> batch) async {
    batch.removeWhere((key) => !_queue.remove(key));
    if (batch.isEmpty) {
      return;
    }
    final List<Completer<void>> requests = [for (final K key in batch) _pending[key]!];
    try {
      await load(List.unmodifiable(batch));
      final List<K> accepted = batch.where((key) => !_closed && !_cancelled.contains(key)).toList();
      if (accepted.isNotEmpty) {
        seed(accepted);
      }
      for (final K key in batch) {
        _pending.remove(key);
        if (_cancelled.remove(key) || _closed) {
          release(key);
        }
      }
      if (accepted.isNotEmpty) {
        onReady?.call();
      }
      for (final request in requests) {
        request.complete();
      }
    } catch (error, stack) {
      for (final (int i, K key) in batch.indexed) {
        if (_pending[key] == requests[i]) {
          _pending.remove(key);
          _cancelled.remove(key);
          if (_resident.remove(key)) {
            _bytes -= _sizes[key] ?? 0;
          }
          release(key);
        }
        requests[i].completeError(error, stack);
      }
    }
  }

  /// Call between frames so no active paint retains a released image.
  void trim() {
    for (final K key in _resident.where((k) => !_visible.contains(k)).toList()) {
      if (!needsTrim) {
        break;
      }
      _resident.remove(key);
      _bytes -= _sizes[key] ?? 0;
      release(key);
    }
  }

  /// Release resident bundles and discard any later asynchronous completions.
  void dispose() {
    _closed = true;
    cancelWhere((_) => true);
    _resident.forEach(release);
    _resident.clear();
    _sizes.clear();
    _bytes = 0;
    _visible.clear();
  }
}
