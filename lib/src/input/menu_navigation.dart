import 'dart:math';

/// Shared commands for keyboards, gamepads and on-screen controls.
enum MenuAction {
  /// Previous row or increase quantity.
  up,

  /// Next row or decrease quantity.
  down,

  /// Previous page or decrease quantity.
  left,

  /// Next page or increase quantity.
  right,

  /// Page back or subtract the large step.
  previousPage,

  /// Page forward or add the large step.
  nextPage,

  /// Select the first item or minimum quantity.
  first,

  /// Select the last item or maximum quantity.
  last,

  /// Confirm the current selection.
  accept,

  /// Request a return to the previous screen.
  cancel,
}

/// Converts a normalized analog stick into one press per tilt. The lower
/// release threshold prevents jitter from producing repeated presses.
class MenuStick {
  /// Set the activation and release levels of a normalized stick.
  MenuStick({this.threshold = .6, this.release = .35}) {
    if (!(release >= 0 && release < threshold && threshold <= 1)) {
      throw ArgumentError('Invalid dead zone');
    }
  }

  /// Minimum magnitude along the dominant axis to activate.
  final double threshold;

  /// Magnitude below which a new direction can be triggered.
  final double release;
  bool _held = false;

  /// Sample both axes, with positive Y pointing down.
  MenuAction? sample(double x, double y) {
    final double amplitude = max(x.abs(), y.abs());
    if (!amplitude.isFinite) {
      return null;
    }
    if (amplitude <= release) {
      _held = false;
    }
    if (_held || amplitude < threshold) {
      return null;
    }
    _held = true;
    if (x.abs() > y.abs()) {
      return x < 0 ? MenuAction.left : MenuAction.right;
    }
    return y < 0 ? MenuAction.up : MenuAction.down;
  }
}

/// Selection and paging state independent of the widget tree.
class PagedMenu<T extends Object> {
  /// Copy the entries and select an initial absolute index.
  PagedMenu(Iterable<T> options, {this.pageSize = 5, int selected = 0, this.wrap = true}) : items = List.unmodifiable(options), _index = selected {
    if (pageSize <= 0 || selected < 0 || selected >= max(1, items.length)) {
      throw ArgumentError('Invalid menu');
    }
  }

  /// Entries in menu order.
  final List<T> items;

  /// Maximum entries shown on a page.
  final int pageSize;

  /// Whether navigation wraps around at the ends.
  final bool wrap;
  int _index;

  /// Absolute selection index, zero for an empty menu.
  int get index => _index;

  /// Zero-based page containing the selection.
  int get page => index ~/ pageSize;

  /// Number of non-empty pages.
  int get pages => (items.length + pageSize - 1) ~/ pageSize;

  /// Selected item, or null for an empty menu.
  T? get current => items.isEmpty ? null : items[index];

  /// Entries on the current page, possibly fewer than the page size.
  List<T> get visible => items.sublist(page * pageSize, min((page + 1) * pageSize, items.length));

  /// Select an absolute position and reveal its page.
  void select(int index) {
    RangeError.checkValidIndex(index, items);
    _index = index;
  }

  /// Apply a navigation command, leaving confirmation to the host.
  void navigate(MenuAction action) {
    if (items.isEmpty) {
      return;
    }
    final int step = switch (action) {
      MenuAction.up || MenuAction.left || MenuAction.previousPage => -1,
      _ => 1,
    };
    int bounded(int i, int length) => wrap ? i % length : i.clamp(0, length - 1);
    switch (action) {
      case MenuAction.up || MenuAction.down:
        _index = bounded(index + step, items.length);
      case MenuAction.previousPage || MenuAction.nextPage || MenuAction.left || MenuAction.right:
        final int next = bounded(page + step, pages);
        _index = min(next * pageSize + index % pageSize, items.length - 1);
      case MenuAction.first:
        _index = 0;
      case MenuAction.last:
        _index = items.length - 1;
      case MenuAction.accept || MenuAction.cancel:
        break;
    }
  }
}

/// A bounded count for purchases, transfers or item use.
class QuantitySelector {
  /// Set the allowed interval and optional starting count.
  QuantitySelector({required this.maximum, this.minimum = 1, int? initial, this.largeStep = 10}) : _value = initial ?? minimum {
    if (minimum < 0 || _value < minimum || _value > maximum || largeStep <= 0) {
      throw ArgumentError('Invalid quantity');
    }
  }

  /// Smallest selectable value, inclusive.
  final int minimum;

  /// Largest selectable value, inclusive.
  final int maximum;

  /// Amount added or subtracted by page commands.
  final int largeStep;
  int _value;

  /// Current count.
  int get value => _value;

  /// Change the count, clamping to the valid range.
  void set(int value) => _value = value.clamp(minimum, maximum);

  /// Apply an incremental, page or endpoint command.
  void navigate(MenuAction action) => set(switch (action) {
    MenuAction.left || MenuAction.down => value - 1,
    MenuAction.right || MenuAction.up => value + 1,
    MenuAction.previousPage => value - largeStep,
    MenuAction.nextPage => value + largeStep,
    MenuAction.first => minimum,
    MenuAction.last => maximum,
    _ => value,
  });
}
