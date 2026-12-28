import 'package:libremon/src/cinematics/sequence.dart';
import 'package:libremon/src/dialogue/conversation.dart';

/// One page of dialogue, with the reward given when it shows.
typedef DialoguePage<T> = ({String speaker, String text, T? reward});

/// A question, with the lines that lead to it.
typedef Question = ({List<String> introduction, String question});

/// Splits [text] into the lines before the question and the question itself.
Question splitQuestion(String text) {
  final List<String> lines = text.trimRight().split('\n');
  final String question = lines.removeLast();
  return (introduction: lines, question: question);
}

/// A presentation adapter may acknowledge immediately, or wait for input.
/// Passing null on the last page preserves the default dismiss action.
class DialogueScript<T> {
  /// Start a branching script with its own local variables.
  static Conversation branch(Map<String, DialogueNode> nodes, String start, {DialogueVariables? variables}) => Conversation(nodes, start, variables: variables);

  /// A script of `(speaker, text)` [lines], with [rewards] by line index.
  DialogueScript(this.lines, {Map<int, T?>? rewards}) : rewards = rewards ?? {};

  /// The lines, as `(speaker, text)`.
  final List<(String, String)> lines;

  /// The reward given with each line, by index.
  final Map<int, T?> rewards;

  /// Shows each page with [show], then calls [then].
  void play(void Function(DialoguePage<T>, Continue?) show, {Continue? then}) {
    Iterable<Beat> pages() sync* {
      for (var i = 0; i < lines.length; i++) {
        final (String speaker, String text) = lines[i];
        final ({T? reward, String speaker, String text}) page = (speaker: speaker, text: text, reward: rewards[i]);
        final bool autoClose = then == null && i == lines.length - 1;
        yield (next) {
          show(page, autoClose ? null : next);
          if (autoClose) {
            next();
          }
        };
      }
    }

    Sequence().play(pages(), then: then);
  }
}
