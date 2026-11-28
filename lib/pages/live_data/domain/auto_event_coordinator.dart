import 'package:smart_car_old/pages/live_data/domain/connection_lifecycle.dart';

enum AutoEventAction { none, initConnection, showConnectionError }

class AutoEventDecision {
  const AutoEventDecision({
    required this.action,
    this.connectionError,
  });

  const AutoEventDecision.none() : this(action: AutoEventAction.none);

  final AutoEventAction action;
  final String? connectionError;
}

abstract class AutoEventCoordinator {
  static AutoEventDecision decide({
    required String event,
    required bool isRunning,
    required bool hasAddress,
  }) {
    if (isRunning) return const AutoEventDecision.none();

    if (event == 'connect') {
      if (hasAddress) {
        return const AutoEventDecision(action: AutoEventAction.initConnection);
      }

      return const AutoEventDecision(
        action: AutoEventAction.showConnectionError,
        connectionError: ConnectionLifecycle.noDevicePairedMessage,
      );
    }

    if (event == 'start_trip' && hasAddress) {
      return const AutoEventDecision(action: AutoEventAction.initConnection);
    }

    return const AutoEventDecision.none();
  }
}
