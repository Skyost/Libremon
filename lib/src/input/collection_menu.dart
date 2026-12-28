import 'dart:math';
import 'package:libremon/src/field/facing.dart';

/// Filtered tabs with a separate cursor per category.
class TabMenu<K extends Object, T extends Object> {
  /// Supply the tab order and initial category.
  TabMenu(this.order, this.current, {this.pageSize = 7}) {
    if (pageSize < 1) {
      throw RangeError.value(pageSize);
    }
  }

  /// Ordered category identifiers.
  final List<K> order;

  /// Active category.
  K current;

  /// Number of visible rows per page.
  final int pageSize;

  /// Saved cursor per tab.
  final positions = <K, int>{};

  /// Filtered groups.
  final visible = <K, List<T>>{};

  /// Nonempty categories.
  List<K> get tabs => order.where(visible.containsKey).toList();

  /// Entries on the active tab.
  List<T> get items => visible[current] ?? <T>[];

  /// Valid absolute row, including after a filter change.
  int get cursor => (positions[current] ?? 0).clamp(0, max(0, items.length - 1));

  /// Center the selected row where possible.
  int get offset => (cursor - pageSize ~/ 2).clamp(0, max(0, items.length - pageSize));

  /// Current item when the menu is nonempty.
  T get selected => items[cursor];

  /// Rebuild with the conjunction of all filters.
  void refresh(Iterable<T> source, {required K Function(T) group, Iterable<bool Function(T)>? filters, Comparator<T>? compare}) {
    visible.clear();
    for (final T item in source) {
      if (filters != null && !filters.every((f) => f(item))) {
        continue;
      }
      final K key = group(item);
      if (order.contains(key)) {
        (visible[key] ??= []).add(item);
      }
    }
    if (tabs.isNotEmpty && !visible.containsKey(current)) {
      current = tabs.first;
    }
    if (compare != null) {
      reorder(compare, retain: false);
    }
  }

  /// Optionally keep the same selected object in each tab.
  void reorder(Comparator<T> compare, {bool retain = true}) {
    for (final MapEntry<K, List<T>> entry in visible.entries) {
      final List<T> list = entry.value;
      final T keep = list[(positions[entry.key] ?? 0).clamp(0, list.length - 1)];
      list.sort(compare);
      if (retain) {
        positions[entry.key] = list.indexOf(keep);
      }
    }
  }

  /// Horizontal input changes categories. Vertical input wraps within one.
  void move(Facing direction) {
    if (tabs.isEmpty) {
      return;
    }
    if (direction.x != 0) {
      current = tabs[(tabs.indexOf(current) + direction.x) % tabs.length];
    } else if (items.isNotEmpty) {
      positions[current] = (cursor + direction.y) % items.length;
    }
  }

  /// Page within the current category.
  void page(int step) {
    if (items.isNotEmpty) {
      positions[current] = (cursor + step * pageSize).clamp(0, items.length - 1);
    }
  }
}

/// Row-major navigation across a stack of storage grids.
class MenuGrid {
  /// Full pages with wrap at the horizontal edge and in each column.
  const MenuGrid(this.columns, this.rows, this.pages) : assert(columns > 0 && rows > 0 && pages > 0, 'Invalid grid');

  /// Slots per row.
  final int columns;

  /// Rows per page.
  final int rows;

  /// Number of pages.
  final int pages;

  /// Capacity per page.
  int get size => columns * rows;

  /// Move to another page, preserving the slot.
  int turn(int slot, int delta) => (slot + delta * size) % (size * pages);

  /// Horizontal overflow continues on the adjacent page in the same row.
  int move(int slot, Facing direction) {
    if (slot < 0 || slot >= size * pages) {
      throw RangeError.value(slot);
    }
    final int x = slot % columns + direction.x;
    final int target = x < 0 || x >= columns ? turn(slot, direction.x) : slot;
    return target ~/ size * size + ((slot ~/ columns + direction.y) % rows) * columns + x % columns;
  }
}
