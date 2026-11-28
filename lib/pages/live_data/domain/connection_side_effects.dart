import 'package:smart_car_old/pages/live_data/domain/connection_lifecycle.dart';

typedef UpdateConnectionStatus = void Function({
  bool? isConnected,
  String? connectionError,
});

class ConnectionSideEffects {
  const ConnectionSideEffects();

  void handleSuccessfulConnection({
    required UpdateConnectionStatus updateConnectionStatus,
  }) {
    updateConnectionStatus(isConnected: true, connectionError: '');
  }

  Future<void> handleConnectionError({
    required UpdateConnectionStatus updateConnectionStatus,
    required bool shouldStopTrip,
    required void Function() showDisconnectedAlert,
    required Future<void> Function() stopTrip,
  }) async {
    updateConnectionStatus(
      isConnected: false,
      connectionError: ConnectionLifecycle.connectionErrorMessage,
    );

    if (!shouldStopTrip) return;

    try {
      showDisconnectedAlert();
    } catch (_) {}

    await stopTrip();
  }
}
