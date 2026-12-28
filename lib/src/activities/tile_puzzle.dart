import 'dart:math';

/// A picture cut into a square grid of pieces, shuffled and rotated.
/// Pick a piece up, put it down elsewhere to swap them, rotate it in hand
/// or in place. Solved when every piece is home with no rotation.
class TilePuzzle {
  /// A shuffled [side] × [side] puzzle, with turned pieces when [rotations] is true.
  TilePuzzle(this.side, {bool rotations = true, Random? random}) : locked = const {}, empty = null, targets = null, pieces = List.generate(side * side, (i) => i), turns = List.filled(side * side, 0) {
    final Random r = random ?? Random();
    do {
      pieces.shuffle(r);
      if (rotations) {
        for (var i = 0; i < turns.length; i++) {
          turns[i] = r.nextInt(4);
        }
      }
    } while (solved);
  }

  /// A puzzle in a saved state.
  TilePuzzle.restore(this.side, this.pieces, this.turns, {this.locked = const {}, this.empty, this.targets});

  /// Slots that cannot be picked up, rotated or used as destinations.
  final Set<int> locked;

  /// Use an empty marker for trays where pieces must move into vacant slots.
  /// Without a marker any two pieces may be swapped.
  final int? empty;

  /// Required piece by slot. Unlisted slots can be used as a staging area.
  /// A null map means that each piece belongs in its own numbered slot.
  final Map<int, int>? targets;

  /// Pieces per row and column.
  final int side;

  /// The piece at each position, and its quarter turns clockwise.
  final List<int> pieces;

  /// The quarter turns of each piece, clockwise.
  final List<int> turns;

  /// The slot of the piece in hand, if any.
  int? held;

  /// Swaps and turns made so far.
  int moves = 0;

  /// Whether every piece is in place and upright.
  bool get solved {
    if (targets case final goals?) {
      return goals.entries.every((e) => pieces[e.key] == e.value && turns[e.key] == 0);
    }
    for (var i = 0; i < pieces.length; i++) {
      if (pieces[i] != i || turns[i] != 0) {
        return false;
      }
    }
    return true;
  }

  /// Picks the piece at [at] up, or swaps it with the held one.
  void select(int at) {
    if (locked.contains(at)) {
      return;
    }
    final int? from = held;
    if (from == null) {
      if (pieces[at] != empty) {
        held = at;
      }
      return;
    }
    if (locked.contains(from) || pieces[from] == empty || (from != at && empty != null && pieces[at] != empty)) {
      return;
    }
    held = null;
    if (from == at) {
      return;
    }
    final int piece = pieces[from];
    final int turn = turns[from];
    pieces[from] = pieces[at];
    turns[from] = turns[at];
    pieces[at] = piece;
    turns[at] = turn;
    moves++;
  }

  /// Turns the piece at [at] a quarter turn.
  void rotate(int at, {bool clockwise = true}) {
    if (locked.contains(at) || pieces[at] == empty) {
      return;
    }
    turns[at] = (turns[at] + (clockwise ? 1 : 3)) % 4;
    moves++;
  }

  /// The state, for a save.
  Map<String, Object> toJson() => {
    'side': side,
    'pieces': pieces,
    'turns': turns,
    'empty': ?empty,
    if (locked.isNotEmpty) 'locked': locked.toList(),
    if (targets != null) 'targets': {for (final e in targets!.entries) e.key.toString(): e.value},
  };

  /// Restores a puzzle saved with [toJson].
  factory TilePuzzle.fromJson(Map<Object?, Object?> json) => TilePuzzle.restore(
    json['side'] as int,
    List<int>.from(json['pieces'] as List<Object?>),
    List<int>.from(json['turns'] as List<Object?>),
    empty: json['empty'] as int?,
    locked: Set<int>.from(json['locked'] as List<Object?>? ?? const []),
    targets: (json['targets'] as Map<Object?, Object?>?)?.map((key, value) => MapEntry(int.parse(key! as String), value! as int)),
  );
}
