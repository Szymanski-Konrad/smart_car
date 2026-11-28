import 'package:flutter_test/flutter_test.dart';
import 'package:smart_car_old/pages/live_data/domain/auto_event_coordinator.dart';
import 'package:smart_car_old/pages/live_data/domain/connection_lifecycle.dart';

void main() {
  group('AutoEventCoordinator.decide', () {
    test('returns none when trip is already running', () {
      final decision = AutoEventCoordinator.decide(
        event: 'connect',
        isRunning: true,
        hasAddress: true,
      );

      expect(decision.action, AutoEventAction.none);
    });

    test('returns initConnection for connect when address exists', () {
      final decision = AutoEventCoordinator.decide(
        event: 'connect',
        isRunning: false,
        hasAddress: true,
      );

      expect(decision.action, AutoEventAction.initConnection);
    });

    test('returns error for connect when no address is configured', () {
      final decision = AutoEventCoordinator.decide(
        event: 'connect',
        isRunning: false,
        hasAddress: false,
      );

      expect(decision.action, AutoEventAction.showConnectionError);
      expect(
        decision.connectionError,
        ConnectionLifecycle.noDevicePairedMessage,
      );
    });

    test('returns initConnection for start_trip when address exists', () {
      final decision = AutoEventCoordinator.decide(
        event: 'start_trip',
        isRunning: false,
        hasAddress: true,
      );

      expect(decision.action, AutoEventAction.initConnection);
    });

    test('returns none for start_trip when no address exists', () {
      final decision = AutoEventCoordinator.decide(
        event: 'start_trip',
        isRunning: false,
        hasAddress: false,
      );

      expect(decision.action, AutoEventAction.none);
    });

    test('returns none for unknown events', () {
      final decision = AutoEventCoordinator.decide(
        event: 'something_else',
        isRunning: false,
        hasAddress: true,
      );

      expect(decision.action, AutoEventAction.none);
    });
  });
}
