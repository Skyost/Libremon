import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:libremon/src/input/menu_navigation.dart';

/// D-pad events use Flutter's arrow keys. Controllers that supply a native
/// button stream instead can feed the same actions through [GameMenu.actions].
MenuAction? menuKey(LogicalKeyboardKey key) => switch (key) {
  LogicalKeyboardKey.arrowUp => MenuAction.up,
  LogicalKeyboardKey.arrowDown => MenuAction.down,
  LogicalKeyboardKey.arrowLeft => MenuAction.left,
  LogicalKeyboardKey.arrowRight => MenuAction.right,
  LogicalKeyboardKey.home => MenuAction.first,
  LogicalKeyboardKey.end => MenuAction.last,
  LogicalKeyboardKey.pageUp || LogicalKeyboardKey.gameButtonLeft1 => MenuAction.previousPage,
  LogicalKeyboardKey.pageDown || LogicalKeyboardKey.gameButtonRight1 => MenuAction.nextPage,
  LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter || LogicalKeyboardKey.space || LogicalKeyboardKey.gameButtonA => MenuAction.accept,
  LogicalKeyboardKey.escape || LogicalKeyboardKey.goBack || LogicalKeyboardKey.gameButtonB => MenuAction.cancel,
  _ => null,
};

class _Controls extends StatefulWidget {
  const _Controls({required this.child, required this.onAction, required this.actions});
  final Widget child;
  final ValueChanged<MenuAction> onAction;
  final Stream<MenuAction>? actions;
  @override
  State<_Controls> createState() => _ControlsState();
}

class _ControlsState extends State<_Controls> {
  final focus = FocusNode();
  StreamSubscription<MenuAction>? subscription;
  void listen() {
    subscription = widget.actions?.listen((action) {
      if (mounted && focus.hasFocus) {
        widget.onAction(action);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    listen();
  }

  @override
  void didUpdateWidget(_Controls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.actions != oldWidget.actions) {
      subscription?.cancel();
      listen();
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: focus,
    autofocus: true,
    descendantsAreFocusable: false,
    onKeyEvent: (_, event) {
      final MenuAction? action = menuKey(event.logicalKey);
      if (action == null) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent || event is KeyRepeatEvent && action != MenuAction.accept && action != MenuAction.cancel) {
        widget.onAction(action);
      }
      return KeyEventResult.handled;
    },
    child: Listener(onPointerDown: (_) => focus.requestFocus(), child: widget.child),
  );
}

class _MenuButton extends StatelessWidget {
  const _MenuButton({required this.child, required this.onPressed, this.selected = false});
  final Widget child;
  final VoidCallback? onPressed;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final Color color = DefaultTextStyle.of(context).style.color ?? const Color(0xffffffff);
    return Semantics(
      button: true,
      enabled: onPressed != null,
      child: MouseRegion(
        cursor: onPressed == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? color.withValues(alpha: .12) : null,
                border: selected ? Border(bottom: BorderSide(color: color, width: 2)) : null,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Opacity(opacity: onPressed == null ? .4 : 1, child: child),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A paginated menu. Keep the model outside the widget to retain the selected
/// row across screen changes. The ambient theme supplies colors and typography.
class GameMenu<T extends Object> extends StatefulWidget {
  /// Render a menu using a caller-owned selection model.
  const GameMenu({
    super.key,
    required this.menu,
    required this.label,
    required this.onSelected,
    required this.onCancel,
    this.actions,
    this.cancelLabel = 'Back',
  });

  /// Paging and selection state shared with the host.
  final PagedMenu<T> menu;

  /// Localized text for each row.
  final String Function(T) label;

  /// Called by tapping an item or accepting the focused row.
  final ValueChanged<T> onSelected;

  /// Called when the player leaves without choosing.
  final VoidCallback onCancel;

  /// Optional controller commands received while this menu has focus.
  final Stream<MenuAction>? actions;

  /// Localized caption for the return button.
  final String cancelLabel;
  @override
  State<GameMenu<T>> createState() => _GameMenuState<T>();
}

class _GameMenuState<T extends Object> extends State<GameMenu<T>> {
  final GlobalKey<State<StatefulWidget>> _selection = GlobalKey();

  void handle(MenuAction action) {
    final PagedMenu<T> menu = widget.menu;
    switch (action) {
      case MenuAction.accept:
        final T? item = menu.current;
        if (item != null) {
          widget.onSelected(item);
        }
      case MenuAction.cancel:
        widget.onCancel();
      default:
        setState(() => menu.navigate(action));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final BuildContext? row = _selection.currentContext;
          if (row != null) {
            Scrollable.ensureVisible(row, alignment: .5);
          }
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final PagedMenu<T> menu = widget.menu;
    return _Controls(
      actions: widget.actions,
      onAction: handle,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, item) in menu.visible.indexed)
              Semantics(
                key: i == menu.index % menu.pageSize ? _selection : null,
                selected: i == menu.index % menu.pageSize,
                child: _MenuButton(
                  selected: i == menu.index % menu.pageSize,
                  onPressed: () {
                    setState(() => menu.select(menu.page * menu.pageSize + i));
                    widget.onSelected(item);
                  },
                  child: Text(widget.label(item)),
                ),
              ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (menu.pages > 1) ...[
                  _MenuButton(
                    onPressed: () => handle(MenuAction.previousPage),
                    child: const Text('‹'),
                  ),
                  Text('${menu.page + 1} / ${menu.pages}'),
                  _MenuButton(onPressed: () => handle(MenuAction.nextPage), child: const Text('›')),
                ],
                _MenuButton(onPressed: widget.onCancel, child: Text(widget.cancelLabel)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Touch and focus controls for a bounded quantity.
class QuantityPicker extends StatefulWidget {
  /// Bind a quantity model and the confirmation callbacks.
  const QuantityPicker({
    super.key,
    required this.quantity,
    required this.onConfirm,
    required this.onCancel,
    this.actions,
    this.format,
    this.confirmLabel = 'OK',
    this.cancelLabel = 'Back',
  });

  /// Mutable count and bounds retained by the host.
  final QuantitySelector quantity;

  /// Receives the selected count on acceptance.
  final ValueChanged<int> onConfirm;

  /// Dismiss the selector without applying the count.
  final VoidCallback onCancel;

  /// Optional display text for the current value.
  final String Function(int)? format;

  /// Optional controller commands received while the picker has focus.
  final Stream<MenuAction>? actions;

  /// Localized caption for accepting the value.
  final String confirmLabel;

  /// Localized caption for leaving the picker.
  final String cancelLabel;

  @override
  State<QuantityPicker> createState() => _QuantityPickerState();
}

class _QuantityPickerState extends State<QuantityPicker> {
  void handle(MenuAction action) {
    switch (action) {
      case MenuAction.accept:
        widget.onConfirm(widget.quantity.value);
      case MenuAction.cancel:
        widget.onCancel();
      default:
        setState(() => widget.quantity.navigate(action));
    }
  }

  @override
  Widget build(BuildContext context) {
    final QuantitySelector q = widget.quantity;
    return _Controls(
      actions: widget.actions,
      onAction: handle,
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _MenuButton(
            onPressed: q.value > q.minimum ? () => handle(MenuAction.previousPage) : null,
            child: Text('−${q.largeStep}'),
          ),
          _MenuButton(
            onPressed: q.value > q.minimum ? () => handle(MenuAction.left) : null,
            child: const Text('−'),
          ),
          Semantics(liveRegion: true, child: Text(widget.format?.call(q.value) ?? '${q.value}')),
          _MenuButton(
            onPressed: q.value < q.maximum ? () => handle(MenuAction.right) : null,
            child: const Text('+'),
          ),
          _MenuButton(
            onPressed: q.value < q.maximum ? () => handle(MenuAction.nextPage) : null,
            child: Text('+${q.largeStep}'),
          ),
          _MenuButton(onPressed: () => handle(MenuAction.accept), child: Text(widget.confirmLabel)),
          _MenuButton(onPressed: widget.onCancel, child: Text(widget.cancelLabel)),
        ],
      ),
    );
  }
}

/// Fade and slide between keyed screens. Outgoing menus cannot receive input.
class GameTransition extends StatelessWidget {
  /// Animate when the screen identity changes.
  const GameTransition({
    super.key,
    required this.screen,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
    this.offset = const Offset(.05, 0),
  });

  /// Stable identifier for a distinct screen.
  final Object screen;

  /// Current screen, the only one receiving input.
  final Widget child;

  /// Time for a screen to enter or leave.
  final Duration duration;

  /// Starting displacement as a fraction of the incoming widget size.
  final Offset offset;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration,
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    layoutBuilder: (current, old) => Stack(
      alignment: Alignment.center,
      children: [
        for (final previous in old)
          ExcludeSemantics(
            child: ExcludeFocus(child: IgnorePointer(child: previous)),
          ),
        ?current,
      ],
    ),
    transitionBuilder: (child, animation) => FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween(begin: offset, end: Offset.zero).animate(animation),
        child: child,
      ),
    ),
    child: KeyedSubtree(key: ValueKey(screen), child: child),
  );
}
