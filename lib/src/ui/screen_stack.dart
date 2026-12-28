import 'package:flutter/foundation.dart';

/// One screen of a [ScreenStack] with its cursor.
class ScreenEntry<P> {
  /// An entry for [screen], its cursor on [selection].
  ScreenEntry(this.screen, {this.selection = 0});

  /// The screen.
  final P screen;

  /// Its cursor.
  int selection;
}

/// The screens of a game, such as the field, a menu, the team and a
/// summary, opened on top of each other.
///
/// Each screen keeps its cursor, so going back returns to the item the
/// player had chosen. [onChange] is called on every change, for example to
/// play a sound or to save when returning to the field.
class ScreenStack<P> extends ChangeNotifier {
  /// A stack starting with [root].
  ScreenStack(P root, {this.onChange}) : _entries = [ScreenEntry(root)];

  final List<ScreenEntry<P>> _entries;

  /// Called when the top screen changes.
  final void Function(P from, P to)? onChange;

  /// The screen on top.
  P get current => _entries.last.screen;

  /// The screen at the bottom, which never closes.
  P get root => _entries.first.screen;

  /// How many screens are open, the root included.
  int get depth => _entries.length;

  /// Every screen, from the root up.
  Iterable<P> get screens => _entries.map((e) => e.screen);

  /// Whether [screen] is open.
  bool contains(P screen) => _entries.any((e) => e.screen == screen);

  /// The cursor of the top screen.
  int get selection => _entries.last.selection;
  set selection(int value) {
    if (_entries.last.selection == value) {
      return;
    }
    _entries.last.selection = value;
    notifyListeners();
  }

  void _changed(P from) {
    if (from != current) {
      onChange?.call(from, current);
    }
    notifyListeners();
  }

  /// Opens [screen] on top, with its cursor at [selection].
  void push(P screen, {int selection = 0}) {
    final P from = current;
    _entries.add(ScreenEntry(screen, selection: selection));
    _changed(from);
  }

  /// Closes the top screen. The root never closes: returns false there.
  bool pop() {
    if (_entries.length == 1) {
      return false;
    }
    final P from = current;
    _entries.removeLast();
    _changed(from);
    return true;
  }

  /// Replaces the top screen.
  void replace(P screen, {int selection = 0}) {
    final P from = current;
    _entries.last = ScreenEntry(screen, selection: selection);
    _changed(from);
  }

  /// Closes screens until [screen] is on top, or back to the root.
  void popTo(P screen) {
    final P from = current;
    while (_entries.length > 1 && current != screen) {
      _entries.removeLast();
    }
    _changed(from);
  }

  /// Closes everything above the root.
  void popToRoot() => popTo(root);

  /// Moves the cursor among [count] choices, wrapping around.
  void navigate(int delta, int count) {
    if (count <= 0) {
      return;
    }
    selection = (selection + delta) % count;
  }
}
