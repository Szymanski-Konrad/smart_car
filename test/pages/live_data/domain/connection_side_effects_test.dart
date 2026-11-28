import 'package:flutter_test/flutter_test.dart';
import 'package:smart_car_old/pages/live_data/domain/connection_lifecycle.dart';
import 'package:smart_car_old/pages/live_data/domain/connection_side_effects.dart';

void main() {
  group('ConnectionSideEffects.handleSuccessfulConnection', () {
    test('updates Android Auto connection status to connected', () {
      final effects = ConnectionSideEffects();
      bool? capturedIsConnected;
      String? capturedConnectionError;

      effects.handleSuccessfulConnection(
        updateConnectionStatus: ({bool? isConnected, String? connectionError}) {
          capturedIsConnected = isConnected;
          capturedConnectionError = connectionError;
        },
      );

      expect(capturedIsConnected, isTrue);
      expect(capturedConnectionError, '');
    });
  });

  group('ConnectionSideEffects.handleConnectionError', () {
    test('always updates Android Auto with connection error message', () async {
      final effects = ConnectionSideEffects();
      bool? capturedIsConnected;
      String? capturedConnectionError;

      await effects.handleConnectionError(
        updateConnectionStatus: ({bool? isConnected, String? connectionError}) {
          capturedIsConnected = isConnected;
          capturedConnectionError = connectionError;
        },
        shouldStopTrip: false,
        showDisconnectedAlert: () {},
        stopTrip: () async {},
      );

      expect(capturedIsConnected, isFalse);
      expect(
        capturedConnectionError,
        ConnectionLifecycle.connectionErrorMessage,
      );
    });

    test('does not call alert or stopTrip when shouldStopTrip is false', () async {
      final effects = ConnectionSideEffects();
      var alertCalled = false;
      var stopCalled = false;

      await effects.handleConnectionError(
        updateConnectionStatus: ({bool? isConnected, String? connectionError}) {},
        shouldStopTrip: false,
        showDisconnectedAlert: () {
          alertCalled = true;
        },
        stopTrip: () async {
          stopCalled = true;
        },
      );

      expect(alertCalled, isFalse);
      expect(stopCalled, isFalse);
    });

    test('calls alert and stopTrip when shouldStopTrip is true', () async {
      final effects = ConnectionSideEffects();
      var alertCalled = false;
      var stopCalled = false;

      await effects.handleConnectionError(
        updateConnectionStatus: ({bool? isConnected, String? connectionError}) {},
        shouldStopTrip: true,
        showDisconnectedAlert: () {
          alertCalled = true;
        },
        stopTrip: () async {
          stopCalled = true;
        },
      );

      expect(alertCalled, isTrue);
      expect(stopCalled, isTrue);
    });

    test('still calls stopTrip when alert throws', () async {
      final effects = ConnectionSideEffects();
      var stopCalled = false;

      await effects.handleConnectionError(
        updateConnectionStatus: ({bool? isConnected, String? connectionError}) {},
        shouldStopTrip: true,
        showDisconnectedAlert: () {
          throw StateError('alert failed');
        },
        stopTrip: () async {
          stopCalled = true;
        },
      );

      expect(stopCalled, isTrue);
    });
  });
}
