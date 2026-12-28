/// Values are owned by one conversation and may be saved by the game.
typedef DialogueVariables = Map<String, String>;

/// A choice may end the conversation or jump to another node.
class DialogueReply {
  /// Visibility is evaluated on display and checked again on selection.
  const DialogueReply(this.label, {this.to, this.when, this.apply});

  /// Text with optional {{variable}} substitutions.
  final String label;

  /// Destination node, or null to finish.
  final String? to;

  /// Eligibility predicate.
  final bool Function(DialogueVariables)? when;

  /// Side effect of the accepted answer.
  final void Function(DialogueVariables)? apply;
}

/// A spoken line or a conditional question.
class DialogueNode {
  /// Nodes without replies continue to [next] when dismissed.
  const DialogueNode(this.speaker, this.text, {this.replies = const [], this.next});

  /// Name of the speaker.
  final String speaker;

  /// Message template.
  final String text;

  /// Responses in display order.
  final List<DialogueReply> replies;

  /// Continuation when there are no eligible replies.
  final String? next;
}

/// One immutable page for a presenter. [choose] expires on transition.
typedef ConversationPage = ({String speaker, String text, List<String> options, void Function(int) choose});

/// Stateful traversal of a dialogue graph, supporting loops and stale input.
class Conversation {
  /// Validate targets before the first action.
  Conversation(Map<String, DialogueNode> nodes, String start, {DialogueVariables? variables}) : _nodes = Map.unmodifiable(nodes), _current = start, variables = variables ?? {} {
    for (final String target in [
      start,
      for (final DialogueNode n in nodes.values) ...[?n.next, for (final DialogueReply r in n.replies) ?r.to],
    ]) {
      if (!nodes.containsKey(target)) {
        throw ArgumentError.value(target);
      }
    }
  }
  final Map<String, DialogueNode> _nodes;

  /// Variables used by templates and actions.
  final DialogueVariables variables;
  String? _current;
  int _generation = 0;

  /// Current node for saving or inspection.
  String? get current => _current;
  String _fill(String text) => text.replaceAllMapped(RegExp(r'\{\{([\w.]+)\}\}'), (m) => variables[m[1]] ?? m[0]!);

  /// Cancel without firing actions.
  void cancel() {
    _current = null;
    _generation++;
  }

  /// Render until the next input. Synchronous acknowledgements are drained
  /// iteratively to avoid growing the call stack on long scripts.
  void play(void Function(ConversationPage) show, {void Function()? then}) {
    final int token = ++_generation;
    bool running = false;
    void pump() {
      if (running || token != _generation) {
        return;
      }
      running = true;
      while (token == _generation) {
        final DialogueNode? node = _nodes[_current];
        if (node == null) {
          _generation++;
          then?.call();
          break;
        }
        final List<DialogueReply> choices = node.replies.where((r) => r.when?.call(variables) ?? true).toList();
        bool consumed = false;
        void select(int i) {
          if (consumed || token != _generation) {
            return;
          }
          if (i < 0 || i >= (choices.isEmpty ? 1 : choices.length)) {
            throw RangeError.value(i);
          }
          consumed = true;
          final DialogueReply? picked = choices.isEmpty ? null : choices[i];
          if (picked?.when?.call(variables) ?? true) {
            _current = picked == null ? node.next : picked.to;
            picked?.apply?.call(variables);
          }
          pump();
        }

        show((speaker: _fill(node.speaker), text: _fill(node.text), options: List<String>.unmodifiable(choices.map((r) => _fill(r.label))), choose: select));
        if (!consumed) {
          break;
        }
      }
      running = false;
    }

    pump();
  }
}
