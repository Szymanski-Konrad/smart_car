import 'package:flutter_test/flutter_test.dart';
import 'package:smart_car_old/pages/live_data/domain/connection_lifecycle.dart';

void main() {
  group('ConnectionLifecycle.shouldIgnoreConnectionError', () {
    test('returns true when already in connecting error state', () {
      final result = ConnectionLifecycle.shouldIgnoreConnectionError(
        isConnectingError: true,
        isTripClosing: false,
      );

      expect(result, isTrue);
    });

    test('returns true when trip is already closing', () {
      final result = ConnectionLifecycle.shouldIgnoreConnectionError(
        isConnectingError: false,
        isTripClosing: true,
      );

      expect(result, isTrue);
    });

    test('returns false for a fresh connection error', () {
      final result = ConnectionLifecycle.shouldIgnoreConnectionError(
        isConnectingError: false,
        isTripClosing: false,
      );

      expect(result, isFalse);
    });
  });

  group('ConnectionLifecycle.shouldStopTripAfterConnectionError', () {
    test('returns true for running live trip', () {
      final result = ConnectionLifecycle.shouldStopTripAfterConnectionError(
        isRunning: true,
        isLocalMode: false,
      );

      expect(result, isTrue);
    });

    test('returns false for local mode replay', () {
      final result = ConnectionLifecycle.shouldStopTripAfterConnectionError(
        isRunning: true,
        isLocalMode: true,
      );

      expect(result, isFalse);
    });

    test('returns false when trip is not running', () {
      final result = ConnectionLifecycle.shouldStopTripAfterConnectionError(
        isRunning: false,
        isLocalMode: false,
      );

      expect(result, isFalse);
    });
  });

  group('ConnectionLifecycle messages', () {
    test('contains non-empty android auto connection error message', () {
      expect(ConnectionLifecycle.connectionErrorMessage, isNotEmpty);
    });

    test('contains non-empty no-device-paired message', () {
      expect(ConnectionLifecycle.noDevicePairedMessage, isNotEmpty);
    });
  });
}
