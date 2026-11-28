enum CommandSendErrorAction { triggerConnectionError, logCommandError }

class CommandSendErrorDecision {
  const CommandSendErrorDecision({
    required this.action,
  });

  final CommandSendErrorAction action;
}

abstract class CommandSendErrorPolicy {
  static CommandSendErrorDecision decide(String error) {
    final normalized = error.toLowerCase();
    final isNotConnected =
        normalized.contains('not_connected') ||
        normalized.contains('not connected');

    if (isNotConnected) {
      return const CommandSendErrorDecision(
        action: CommandSendErrorAction.triggerConnectionError,
      );
    }

    return const CommandSendErrorDecision(
      action: CommandSendErrorAction.logCommandError,
    );
  }
}
