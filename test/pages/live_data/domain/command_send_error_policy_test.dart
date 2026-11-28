import 'package:flutter_test/flutter_test.dart';
import 'package:smart_car_old/pages/live_data/domain/command_send_error_policy.dart';

void main() {
  group('CommandSendErrorPolicy.decide', () {
    test('triggers connection error for NOT_CONNECTED token', () {
      final decision = CommandSendErrorPolicy.decide('Error: NOT_CONNECTED');

      expect(
        decision.action,
        CommandSendErrorAction.triggerConnectionError,
      );
    });

    test('triggers connection error for human-readable not connected text', () {
      final decision = CommandSendErrorPolicy.decide(
        'Socket is not connected to remote',
      );

      expect(
        decision.action,
        CommandSendErrorAction.triggerConnectionError,
      );
    });

    test('logs generic command errors', () {
      final decision = CommandSendErrorPolicy.decide('TIMEOUT while sending');

      expect(decision.action, CommandSendErrorAction.logCommandError);
    });
  });
}
