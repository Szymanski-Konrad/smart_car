abstract class ConnectionLifecycle {
  static const String noDevicePairedMessage =
      'No OBD device paired. Open Smart Car on your phone and select a Bluetooth adapter.';

  static const String connectionErrorMessage =
      'Could not connect to OBD device. Make sure it is powered on and in Bluetooth range.';

  static bool shouldIgnoreConnectionError({
    required bool isConnectingError,
    required bool isTripClosing,
  }) {
    return isConnectingError || isTripClosing;
  }

  static bool shouldStopTripAfterConnectionError({
    required bool isRunning,
    required bool isLocalMode,
  }) {
    return isRunning && !isLocalMode;
  }
}
