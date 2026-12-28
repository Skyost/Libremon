/// One development-only command. Throw [FormatException] on invalid input
/// before making any change. Commands are synchronous while play is paused.
class DebugCommand {
  /// [usage] is also displayed when the user requests help.
  const DebugCommand(this.name, this.usage, this.run);

  /// Derive the name from a usage string and enforce the argument count.
  factory DebugCommand.syntax(String usage, int minimum, int maximum, String Function(List<String>) handle) {
    if (minimum < 0 || maximum < minimum) {
      throw ArgumentError('Invalid argument count');
    }
    return DebugCommand(usage.split(' ').first, usage, (args) {
      if (args.length < minimum || args.length > maximum) {
        throw FormatException(usage);
      }
      return handle(args);
    });
  }

  /// Single token, compared case-insensitively.
  final String name;

  /// Human-readable syntax including example arguments.
  final String usage;

  /// Validates arguments and returns a report.
  final String Function(List<String>) run;
}

/// A local registry. It never evaluates source or invokes shell commands.
class DebugCommands {
  /// [blocked] can explain why a command is currently unsafe.
  DebugCommands(Iterable<DebugCommand> commands, {this.blocked, this.unknown = 'Unknown command'}) {
    for (final DebugCommand command in commands) {
      final String key = command.name.toLowerCase();
      if (key.isEmpty || key.contains(RegExp(r'\s')) || key == '?' || _actions.containsKey(key)) {
        throw ArgumentError.value(command.name);
      }
      _actions[key] = command;
    }
  }

  /// Optional availability check evaluated again on every invocation.
  final String? Function(String name)? blocked;

  /// Localized error for an unregistered operation.
  final String unknown;
  final _actions = <String, DebugCommand>{};

  /// Registered commands in presentation order.
  Iterable<DebugCommand> get actions => _actions.values;

  /// Empty input and a question mark show the command list.
  String execute(String input) {
    final List<String> tokens = input.trim().split(RegExp(r'\s+'));
    final String key = tokens.first.toLowerCase();
    if (key.isEmpty || key == '?') {
      return actions.map((command) => command.usage).join('\n');
    }
    final DebugCommand? command = _actions[key];
    if (command == null) {
      throw FormatException('$unknown • $key');
    }
    final String? reason = blocked?.call(key);
    if (reason != null) {
      throw FormatException(reason);
    }
    return command.run(tokens.sublist(1));
  }
}
