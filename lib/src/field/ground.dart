import 'package:libremon/src/field/facing.dart';
import 'package:libremon/src/field/placement.dart';

/// The owners of solid ground. A rejected multi-cell placement leaves no
/// partial reservation. Pass the same predicate as the navigation layer.
final class FootprintGrid<T extends Object> {
  /// Only cells accepted by [supports] may be claimed.
  FootprintGrid(this.supports);

  /// Usually excludes portals, walkable ground and navigable water.
  final bool Function(Cell) supports;
  final _owners = <Cell, T>{};

  /// Object rooted here, independently of any overhanging canopy.
  T? operator [](Cell cell) => _owners[cell];

  /// Whether this foundation is still available.
  bool free(Cell cell) => !_owners.containsKey(cell) && supports(cell);

  /// All cells occupied by placed objects.
  Iterable<Cell> get cells => _owners.keys;

  /// Attempts the whole placement before changing the grid.
  bool reserve(T object, Iterable<Cell> footprint) {
    final Set<Cell> cells = footprint.toSet();
    if (cells.isEmpty || !cells.every(free)) {
      return false;
    }
    for (final cell in cells) {
      _owners[cell] = object;
    }
    return true;
  }

  /// Largest available rectangle in [plot] touching the south edge at [column].
  /// This keeps the door fixed when a house backs onto a path or a neighbour.
  CellBox? fitFront(CellBox plot, int column) {
    final int bottom = plot.origin.y + plot.height - 1;
    if (!plot.contains(Cell(column, bottom))) {
      return null;
    }
    CellBox? best;
    int left = plot.origin.x;
    int right = left + plot.width - 1;
    for (var y = bottom; y >= plot.origin.y; y--) {
      if (!free(Cell(column, y))) {
        break;
      }
      for (int x = column - 1; x >= left; x--) {
        if (!free(Cell(x, y))) {
          left = x + 1;
          break;
        }
      }
      for (int x = column + 1; x <= right; x++) {
        if (!free(Cell(x, y))) {
          right = x - 1;
          break;
        }
      }
      final int width = right - left + 1;
      final int height = bottom - y + 1;
      if (best == null || width * height > best.width * best.height) {
        best = CellBox(Cell(left, y), width, height);
      }
    }
    return best;
  }
}

/// One sample of a continuous field. [rgb] is an opaque 24-bit colour.
typedef GroundSample = ({double height, int rgb});

/// A mesh lattice with two intervals per tile. Even coordinates are cell
/// boundaries, odd coordinates are centres. A vertex depends only on the
/// cells touching it, so chunks computed separately meet exactly.
final class GroundLattice {
  /// [read] should resolve adjacent maps in the same coordinate system.
  const GroundLattice(this.read);

  /// Material and elevation at a cell centre.
  final GroundSample Function(Cell) read;

  /// Cell containing a half-tile sample. An edge belongs to the cell
  /// to its east or south. A map to the west or north has negative
  /// coordinates here. Right shifts would be unsigned on JavaScript.
  static Cell cellAt(int x, int y) => Cell((x * .5).floor(), (y * .5).floor());

  /// Sample at (x / 2, y / 2), including negative coordinates.
  GroundSample at(int x, int y) {
    final GroundSample a = read(cellAt(x - 1, y - 1));
    if (x.isOdd && y.isOdd) {
      return a;
    }
    final GroundSample b = read(cellAt(x, y - 1));
    final GroundSample c = read(cellAt(x - 1, y));
    final GroundSample d = read(cellAt(x, y));
    int channel(int shift) => (((a.rgb >> shift) & 255) + ((b.rgb >> shift) & 255) + ((c.rgb >> shift) & 255) + ((d.rgb >> shift) & 255) + 2) >> 2;
    return (
      height: (a.height + b.height + c.height + d.height) * .25,
      rgb: (channel(16) << 16) | (channel(8) << 8) | channel(0),
    );
  }
}

/// A boundary segment in half-tile coordinates, relative to a grid corner.
typedef ContourEdge = (Cell, Cell);

/// Marching squares at a shared corner. Only edge-connected terrain joins.
/// In the ambiguous diagonal cases, each occupied corner gets its own arc.
Iterable<ContourEdge> contourAt(Cell corner, bool Function(Cell) inside) sync* {
  final bool nw = inside(corner + const Cell(-1, -1));
  final bool ne = inside(corner + const Cell(0, -1));
  final bool se = inside(corner);
  final bool sw = inside(corner + const Cell(-1, 0));
  const Cell n = Cell(0, -1);
  const Cell e = Cell(1, 0);
  const Cell s = Cell(0, 1);
  const Cell w = Cell(-1, 0);
  if (nw == se && ne == sw && nw != ne) {
    yield nw ? (w, n) : (n, e);
    yield nw ? (e, s) : (s, w);
    return;
  }
  final crossings = [if (nw != ne) n, if (ne != se) e, if (se != sw) s, if (sw != nw) w];
  if (crossings.length == 2) {
    yield (crossings.first, crossings.last);
  }
}
