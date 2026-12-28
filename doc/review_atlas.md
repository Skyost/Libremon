# Offline review atlas

Use [`ReviewAtlas`](../lib/src/tools/review_atlas.dart) to review neighbouring maps in a browser.
The game renders its own art. The publisher builds a zoomable atlas with two lighting passes,
a comparison slider, doors, collision overlays and local notes. The browser controls are in French.

The viewer runs from a local folder without a server or a Flutter application.
This developer tool is separate from the in-game `RegionalAtlas` and `AtlasView`.

## Place the maps

Give `ReviewAtlas` the same `MapLinks` that the game uses. Anchor one map per connected group.
The remaining origins follow the openings and shifts, in either direction.
Unanchored maps with no seams remain accessible through doors and search.

```dart
import 'package:libremon/tools.dart';

final atlas = ReviewAtlas<String>(
  MapLinks<String>(
    const {'pier': (33, 4), 'beach': (5, 5), 'inn': (2, 2)},
    const [(from: 'pier', side: Facing.right, low: 0, high: 3, to: 'beach', shift: 1)],
  ),
  anchors: const {'pier': Cell(0, 0)},
  id: (name) => name,
);
```

The beach starts at `(33, -1)`. The inn has no world origin. Map IDs must be unique,
stable filename stems using ASCII letters, digits, underscores and internal hyphens.

## Capture the views

Iterate over `atlas.shots()`. Each shot specifies the map to load and a filename stem.
For each of the two hours in the catalogue, write `<shot.key>-<hour>.png`.
Fix the weather, clock and animation phase so that the comparison is meaningful.
[`renderToImage`](../lib/src/tools/contact_sheet.dart) can capture a scene painted to a Flutter canvas.

- If `shot.center` is null, render the whole map with its top left corner at the origin.
  The output size in pixels is the number of columns and rows multiplied by the projected cell dimensions.
- Otherwise render one camera window, centred on `shot.center` in local cell units.
  Multiply each coordinate by its projected cell dimension before positioning the camera.
  Each side of a seam has its own shot of the same world point. This preserves overhanging
  trees, buildings and shadows that may look clipped where the full plates meet.

Write a UTF-8 `catalog.json` in the same folder. The following example matches the layout above.

```dart
final catalogue = {
  'project': 'harbour',
  'title': 'Le Port',
  'size': [9, 7],
  'window': [90, 42],
  'hours': [8, 19],
  'kinds': ['Bois', 'Mer'],
  'regions': {'Baie': [0, -4]},
  'maps': [
    {
      ...atlas.geometry('pier'),
      'title': 'Jetée',
      'region': 'Baie',
      'landmark': true,
      'cells': List.filled(33 * 4, 0),
      'doors': [[2, 0, 'inn', 0, 1]],
    },
    {...atlas.geometry('beach'), 'title': 'Plage', 'region': 'Baie', 'cells': List.filled(25, 6)},
    {...atlas.geometry('inn'), 'title': 'Auberge', 'cells': [0, 0, 1, 0]},
  ],
  'seams': atlas.seams,
};
```

| Field | Meaning |
| --- | --- |
| `project`, `title` | Stable project ID for saved notes and comparisons, and the displayed name. |
| `size`, `window` | Projected width and height in pixels of one cell and of a seam shot. |
| `hours` | Two distinct integer hours, day first. |
| `kinds`, `cells` | Up to 64 terrain labels. Store one byte per cell in row-major order. Multiply the terrain index by four and add 0 for floor, 1 for an obstacle or 2 for water. |
| `doors` | Optional list of source x, source y, destination ID, arrival x and arrival y. Cell coordinates start at zero. |
| `regions`, `region` | Optional overview labels with world coordinates, and a region name on each member map. |
| `landmark`, `type`, `code`, `n` | Optional prominent label flag, display category, searchable code and ordinal. |
| `note` | Optional explanation of the game's layout and rendering choices in the viewer help. |

## Publish and update

The [publisher](../tool/atlas/review_atlas.py) uses Python 3.9+ and Pillow 9.1+ with WebP.
Run from the Libremon checkout, replacing `captures` with the folder containing the PNGs.

```sh
python3 tool/atlas/review_atlas.py --frames captures --output artifacts/atlas --portable
```

Open `artifacts/atlas/index.html` for full resolution. The optional `Atlas-portable.html`
embeds previews at one third of the original dimensions and full-size seam shots.
The viewer opens only the tiles it needs at the current zoom.

Reuse an output directory for comparisons with the last edition or pass a separate
`--reference` directory. Only maps with matching dimensions can be compared.
The publisher checks image sizes, map placement, doors and reused files before replacing the catalogue.

For a local edit, `--areas pier` includes the pier, the beach and all seams touching either map.
To automate capture, call `review_atlas.main(output_path, capture)` from a game wrapper.
The callback receives a temporary frames path and the expanded list of map IDs.
Pass the selection to `atlas.shots(selected: ...)` as a set of game keys.
An empty list requests a full capture, so pass null in that case.
Rebuild all maps when changing shared rendering rules or connections.

Press **R** to inspect a seam, then **Caméra du jeu** to switch sides. **P** reveals doors,
**C** shows fixed obstacles and water, and **N** changes the hour. Right-click a cell to
record a note. Export notes as JSON before moving to another browser or machine.

Run the geometry and publisher tests from the package root.

```sh
flutter test test/review_atlas_test.dart
python3 -m unittest discover -s tool/atlas
```

## Optional diagnostics

Open **Diagnostic** with **D**. The publisher compares the two lossless camera shots at
each hour. A channel difference of at least 24 by day or 14 at night counts as a changed
pixel. The overlay groups pixels in 8 × 8 blocks at least 20% full. Ranking favours changes
visible at both hours and close to the crossing. A full projected cell of persistent changes,
a quarter of a cell around the opening, or eight cells of dense blocks at one hour trigger
a visual review. These thresholds never reject a build. Freeze phase, weather and mobile
actors in the game capture code.

Games may provide a UTF-8 `diagnostics.json` alongside `catalog.json`. Its optional fields are

- `layers`, a list of objects with a unique `name`, a `colors` list of pairs
  `[label, "#rrggbb"]` and `grids` keyed by map ID. Each grid holds one base64-encoded byte
  per cell in row-major order. Zero is transparent. The first colour is numbered one.
- `findings`, a list of `[mapId, x, y, rule, detail, isError]` points for the inspector.
- `receivers`, grids of the same form identifying shadow supports. The values 1 through 4
  describe ground, water, wall and timber. For each supplied map write an unshaded
  `shadow-<id>.png` matching the daytime frame. The tool highlights cells where at least
  10% of pixels lose 12 or more luma units. Incremental builds reuse the shadow grid of
  untouched maps when available.
