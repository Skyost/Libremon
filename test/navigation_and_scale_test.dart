import 'dart:async';
import 'dart:math' show Point;
import 'dart:ui' show PictureRecorder;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/actors.dart';
import 'package:libremon/rendering.dart';
import 'package:libremon/ui.dart';

Widget app(Widget child) => WidgetsApp(
  color: const Color(0xff000000),
  builder: (context, _) => Center(child: child),
);

void main() {
  test('Passing offsets scale independently on both projected axes', () {
    FollowerTrail passing(Size tile, Facing direction, bool free) {
      final result = FollowerTrail(const Cell(0, 0), cellSize: tile);
      result.step(direction.delta, facing: direction);
      result.step(direction.delta + direction.delta, facing: direction);
      result.step(direction.delta, facing: direction.opposite, free: (_) => free);
      result.progress = .5;
      return result;
    }

    const size = Size(64, 16);
    Offset foot(Cell p) => Offset(p.x * size.width, p.y * size.height);
    expect(passing(size, Facing.right, true).followerAt(foot), const Offset(96, -15));
    expect(passing(size, Facing.down, true).followerAt(foot), const Offset(52, 24));
    final FollowerTrail narrow = passing(size, Facing.down, false);
    expect(narrow.leaderAt(foot), const Offset(-22, 24));
    expect(narrow.followerAt(foot), const Offset(22, 24));
    narrow.reset(const Cell(1, 1));
    expect(narrow.followerAt(foot), const Offset(64, 16));
    expect(() => FollowerTrail(const Cell(0, 0), cellSize: Size.zero), throwsArgumentError);
  });

  test('Camera projection matches the canvas transform and preserves the pose', () {
    const size = Size(320, 180);
    final rig = CameraRig(viewport: const Point(320, 180), center: const Point(40, 70), zoom: 2);
    final CameraPose pose = rig.pose;
    final recorder = PictureRecorder();
    final canvas = Canvas(recorder);
    pose.applyTo(canvas, size);
    final matrix = Matrix4.fromFloat64List(canvas.getTransform());
    for (final Offset point in const [Offset.zero, Offset(45, 80), Offset(40, 70)]) {
      expect(MatrixUtils.transformPoint(matrix, point), pose.project(point, size));
    }
    expect(pose.project(const Offset(40, 70), size), const Offset(160, 90));
    expect(rig.pose, pose);
    recorder.endRecording().dispose();
  });

  test('Stick hysteresis, partial final page, wrapping and empty menus', () {
    final stick = MenuStick();
    expect(stick.sample(.1, -.8), MenuAction.up);
    expect(stick.sample(.1, -.45), isNull);
    expect(stick.sample(.1, -.8), isNull);
    expect(stick.sample(.1, -.1), isNull);
    expect(stick.sample(1, 0), MenuAction.right);
    final PagedMenu<int> menu = PagedMenu([1, 2, 3, 4], pageSize: 3, selected: 2);
    menu.navigate(MenuAction.nextPage);
    expect(menu.visible, [4]);
    expect(menu.current, 4);
    menu.navigate(MenuAction.down);
    expect(menu.index, 0);
    final empty = PagedMenu<int>([])..navigate(MenuAction.up);
    expect(empty.current, isNull);
    expect(empty.pages, 0);
    expect(empty.visible, isEmpty);
    expect(() => QuantitySelector(maximum: 0), throwsArgumentError);
  });

  testWidgets('Page by keyboard, select by gamepad, back from a controller stream and tap', (
    tester,
  ) async {
    final picks = <String>[];
    final actions = StreamController<MenuAction>.broadcast(sync: true);
    addTearDown(actions.close);
    final PagedMenu<String> menu = PagedMenu(['Bark', 'Star', 'Path', 'Milk', 'Water'], pageSize: 2);
    await tester.pumpWidget(
      app(
        GameMenu(
          menu: menu,
          label: (s) => s,
          onSelected: picks.add,
          onCancel: () => picks.add('back'),
          actions: actions.stream,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.pageDown);
    await tester.pump();
    expect(find.text('Path'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonA);
    expect(picks, ['Milk']);
    actions.add(MenuAction.cancel);
    expect(picks.last, 'back');
    await tester.tap(find.text('›'));
    await tester.pump();
    await tester.tap(find.text('Water'));
    await tester.pump();
    expect(menu.current, 'Water');
    expect(picks, ['Milk', 'back', 'Water']);
    await tester.pumpWidget(const SizedBox());
    expect(actions.hasListener, isFalse);
  });

  testWidgets('Quantity clamps, page increments, confirmation and cancel', (tester) async {
    final quantity = QuantitySelector(maximum: 15);
    final values = <int>[];
    await tester.pumpWidget(
      app(
        QuantityPicker(
          quantity: quantity,
          onConfirm: values.add,
          onCancel: () => values.add(-1),
          format: (n) => 'Quantity $n',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('+10'));
    await tester.pump();
    expect(find.text('Quantity 11'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonRight1);
    await tester.pump();
    await tester.tap(find.text('+'));
    await tester.pump();
    expect(quantity.value, 15);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pump();
    await tester.tap(find.text('OK'));
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
    expect(values, [15, 1, -1]);
  });

  testWidgets('Only the incoming screen accepts input while fading', (tester) async {
    final actions = StreamController<MenuAction>.broadcast(sync: true);
    addTearDown(actions.close);
    final picked = <String>[];
    Widget show(String name) => app(
      GameTransition(
        screen: name,
        child: GameMenu(
          menu: PagedMenu([name]),
          label: (v) => v,
          actions: actions.stream,
          onSelected: picked.add,
          onCancel: () {},
        ),
      ),
    );
    await tester.pumpWidget(show('forest'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(show('river'));
    await tester.pump(const Duration(milliseconds: 90));
    expect(find.text('forest'), findsOneWidget);
    expect(find.text('river'), findsOneWidget);
    actions.add(MenuAction.accept);
    expect(picked, ['river']);
    await tester.pumpAndSettle();
    expect(find.text('forest'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(picked, ['river', 'river']);
  });
}
