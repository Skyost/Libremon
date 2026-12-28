import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon_example/main.dart';
import 'package:libremon_example/world.dart';

void main() {
  void run(World world, double seconds) {
    for (var i = 0; i < seconds * 60; i++) {
      world.tick(1 / 60);
    }
  }

  test('A short tap turns the hero without a step', () {
    final world = World();
    addTearDown(world.dispose);
    world.input.press(Facing.right, facing: world.facing);
    run(world, .05);
    world.input.held.remove(Facing.right);
    run(world, 1);
    expect(world.facing, Facing.right);
    expect(world.hero, const Cell(5, 5));
  });

  test('The hero walks up to the guide, who greets them once', () {
    final world = World();
    addTearDown(world.dispose);
    world.input.press(Facing.right, facing: world.facing);
    run(world, 2);
    expect(world.hero, const Cell(7, 5));
    world.interact();
    expect(world.talking, isTrue);
    expect(world.events.history.last.id, 'first meeting');
    world.talking = false;
    world.interact();
    expect(world.events.history.last.id, 'small talk');
  });

  testWidgets('The arrow keys and the space bar play the whole scene', (tester) async {
    await tester.pumpWidget(const Directionality(textDirection: TextDirection.ltr, child: GameView()));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Guide'), findsOneWidget);
    for (var i = 0; i < 20 && find.text('Guide').evaluate().isNotEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
    }
    expect(find.text('Guide'), findsNothing);
  });
}
