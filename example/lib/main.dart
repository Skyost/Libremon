import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:libremon/libremon.dart';
import 'package:libremon_example/world.dart';
import 'package:libremon_example/world_painter.dart';

void main() => runApp(
  WidgetsApp(
    title: 'Libremon example',
    color: const Color(0xff24543a),
    debugShowCheckedModeBanner: false,
    builder: (_, _) => const GameView(),
  ),
);

/// Connects the [World] to the clock, the keyboard and the screen.
class GameView extends StatefulWidget {
  /// Creates the view, with its own world.
  const GameView({super.key});

  @override
  State<GameView> createState() => _GameViewState();
}

class _GameViewState extends State<GameView> with SingleTickerProviderStateMixin {
  static final _directions = <LogicalKeyboardKey, Facing>{
    LogicalKeyboardKey.arrowUp: Facing.up,
    LogicalKeyboardKey.arrowDown: Facing.down,
    LogicalKeyboardKey.arrowLeft: Facing.left,
    LogicalKeyboardKey.arrowRight: Facing.right,
  };

  final World _world = World();
  late final Ticker _ticker = createTicker(_onFrame);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _world.dispose();
    super.dispose();
  }

  void _onFrame(Duration now) {
    final double seconds = (now - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = now;
    // A long pause, such as a hidden window, must not make the hero jump.
    _world.tick(min(seconds, .1));
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final Facing? direction = _directions[event.logicalKey];
    if (direction != null) {
      if (event is KeyUpEvent) {
        _world.input.held.remove(direction);
      } else if (event is KeyDownEvent && !_world.talking) {
        _world.input.press(direction, facing: _world.facing);
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      if (event is KeyDownEvent) {
        _world.interact();
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    autofocus: true,
    onKeyEvent: _onKey,
    child: LayoutBuilder(
      builder: (_, constraints) {
        _world.camera.resize(Point(constraints.maxWidth, constraints.maxHeight));
        return Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: WorldPainter(_world)),
            Positioned(
              left: 16,
              right: 16,
              bottom: 16,
              child: ListenableBuilder(
                listenable: _world,
                builder: (_, _) => _world.talking
                    ? DialogueBox(
                        reveal: _world.message,
                        speaker: 'Guide',
                        style: const TextStyle(color: Color(0xff2b3440), fontSize: 18, height: 1.3),
                        onAdvance: _world.interact,
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        );
      },
    ),
  );
}
