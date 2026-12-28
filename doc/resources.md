# Loading and caches

`ResourcePool` loads bundles of assets, keeps the useful ones and releases the others. For maps,
see also [Preparing the next maps](tiled.md#preparing-the-next-maps).

## Using a pool

Use one key per independently disposable bundle. Await `sync` when the caller
needs to draw immediately. Otherwise use `ready` and subscribe to `onReady`.
Simultaneous requests share a load. An unsuccessful batch releases partial
resources and a later request can retry. Pass neighbors in `ahead` in priority
order. The capacity is a soft limit while visible keys exceed it.

```dart
final pool = ResourcePool<int>(
  capacity: 48,
  load: loadBundles,
  release: releaseBundle,
  onReady: requestRepaint,
);
await pool.sync([3, 5], ahead: [2, 4, 6]);
// Between frames, after releasing any previous paint references.
pool.trim();
// When the session ends.
pool.dispose();
```

Keep references used by permanent scenery outside the eviction set. A host
that shares underlying textures across bundles must track their ownership.
Call `seed` only for fully loaded bundles. Disposing the pool also reclaims
late completions without starting a redraw.

## Memory and priorities

`ResourcePool.sync` pins visible keys, orders each group by descending priority and admits speculative keys using known sizes. `bytesOf` measures a loaded bundle. A first load can exceed `maxBytes` until `trim` runs between frames. Count shared or permanent textures outside the pool. With `batchSize`, one queue serves all requests and `nextFrame` yields between slices. `cancelWhere` removes queued work. Running decodes finish and release their results unless requested again. `discardStale` applies this rule to every new view. Release callbacks must tolerate partially loaded bundles.
