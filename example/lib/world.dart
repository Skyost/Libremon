import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:libremon/libremon.dart';

/// The size of a cell in world units.
const double tile = 32;

/// Seconds the hero takes to cross a cell.
const double stepDuration = .22;

/// The rules of the game. Nothing here draws anything.
class World extends ChangeNotifier {
  /// Creates the world and points the camera at the hero.
  World() {
    camera.follow(() => (heroPosition + const Point(.5, .5)) * tile);
  }

  /// The terrain: `#` is a tree, `~` is water and `.` is grass.
  final FieldMap map = FieldMap.parse(
    const [
      '################',
      '#..............#',
      '#...##.........#',
      '#...##....~~~..#',
      '#.........~~~~.#',
      '#..........~~~.#',
      '#..............#',
      '#..##......##..#',
      '#..............#',
      '################',
    ],
    const {'.': Surface.floor, '#': Surface.wall, '~': Surface.water},
  );

  /// Where the guide stands.
  final Cell guide = const Cell(8, 5);

  /// Stops the hero in front of trees, water and the guide.
  late final FieldCollision collision = FieldCollision(map, occupied: (cell) => cell == guide);

  /// The directions the player holds.
  final DirectionBuffer<Facing> input = DirectionBuffer<Facing>();

  /// The message on screen, revealed letter by letter.
  final TextReveal message = TextReveal();

  /// Keeps the hero in view without showing anything beyond the map.
  late final CameraRig camera = CameraRig(
    viewport: const Point(480, 320),
    zoom: 1.5,
    bounds: Rectangle(0, 0, map.width * tile, map.height * tile),
  );

  /// What happens when the hero interacts with something. The first rule whose conditions hold runs.
  late final EventRouter<World> events = EventRouter<World>([
    EventRule(
      'first meeting',
      (Trigger.interact, 'guide'),
      (world) {
        world.metGuide = true;
        world.say('Welcome to the valley! Walk around with the arrow keys. Come back and see me whenever you like.');
      },
      when: {'has not met the guide': (world) => !world.metGuide},
    ),
    EventRule(
      'small talk',
      (Trigger.interact, 'guide'),
      (world) => world.say('The lake is lovely today, is it not?'),
    ),
  ]);

  /// Whether the hero has talked to the guide.
  bool metGuide = false;

  /// Whether a message is on screen.
  bool talking = false;

  /// The cell the hero stands on, or walks to.
  Cell hero = const Cell(5, 5);

  /// Where the hero looks.
  Facing facing = Facing.down;

  Cell _previous = const Cell(5, 5);
  double _progress = 1;
  double _turning = 0;

  /// The position of the hero in cells, between two cells during a step.
  Point<double> get heroPosition => Point(
    _previous.x + (hero.x - _previous.x) * _progress,
    _previous.y + (hero.y - _previous.y) * _progress,
  );

  /// Shows [text] and stops the hero.
  void say(String text) {
    talking = true;
    input.clear();
    message.show(text);
    notifyListeners();
  }

  /// Turns the page of the current message, or uses what the hero faces.
  void interact() {
    if (talking) {
      talking = message.advance();
      notifyListeners();
    } else if (_progress == 1 && hero + facing.delta == guide) {
      events.dispatch((Trigger.interact, 'guide'), this);
    }
  }

  /// Moves the game forward by [seconds].
  void tick(double seconds) {
    input.advance(seconds);
    if (talking) {
      message.tick(seconds);
    }
    _walk(seconds);
    camera.tick(seconds);
    notifyListeners();
  }

  void _walk(double seconds) {
    _turning = max(0, _turning - seconds);
    double left = seconds;
    while (left > 0) {
      if (_progress == 1 && !_startStep()) {
        return;
      }
      final ({double progress, double remaining}) step = advanceStep(_progress, stepDuration, left);
      _progress = step.progress;
      left = step.remaining;
    }
  }

  bool _startStep() {
    if (talking || _turning > 0) {
      return false;
    }
    final ({Facing direction, bool turnOnly})? move = input.consume(facing);
    if (move == null) {
      return false;
    }
    facing = move.direction;
    if (move.turnOnly) {
      // Leaves the player time to release the key before the first step.
      _turning = input.turnDelay;
      return false;
    }
    final Cell? destination = collision.destination(hero, facing);
    if (destination == null) {
      return false;
    }
    _previous = hero;
    hero = destination;
    _progress = 0;
    return true;
  }

  @override
  void dispose() {
    message.dispose();
    super.dispose();
  }
}
