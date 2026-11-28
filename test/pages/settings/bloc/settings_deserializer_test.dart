import 'package:flutter_test/flutter_test.dart';
import 'package:smart_car_old/models/settings.dart';
import 'package:smart_car_old/models/statistics.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_deserializer.dart';

void main() {
  group('SettingsDeserializer.parseSettings', () {
    test('returns default settings for null JSON', () {
      final settings = SettingsDeserializer.parseSettings(
        null,
        localFiles: const ['fallback.json'],
      );

      expect(settings, equals(Settings(selectedJson: 'fallback.json')));
    });

    test('returns parsed settings for valid JSON', () {
      const rawJson =
          '{"engineCapacity":1998,"horsepower":150,"selectedJson":"valid.json","fuelPrice":7.1}';

      final settings = SettingsDeserializer.parseSettings(
        rawJson,
        localFiles: const ['valid.json', 'fallback.json'],
      );

      expect(settings.engineCapacity, 1998);
      expect(settings.horsepower, 150);
      expect(settings.selectedJson, 'valid.json');
      expect(settings.fuelPrice, 7.1);
    });

    test('normalizes selectedJson when not present in allowed local files', () {
      const rawJson = '{"selectedJson":"missing.json"}';

      final settings = SettingsDeserializer.parseSettings(
        rawJson,
        localFiles: const ['allowed.json'],
      );

      expect(settings.selectedJson, 'allowed.json');
    });

    test('logs and falls back to defaults for invalid JSON', () {
      final messages = <String>[];

      final settings = SettingsDeserializer.parseSettings(
        '{not-json}',
        localFiles: const ['allowed.json'],
        onError: messages.add,
      );

      expect(settings, equals(Settings(selectedJson: 'allowed.json')));
      expect(messages, hasLength(1));
      expect(messages.first, contains('invalid JSON'));
    });
  });

  group('SettingsDeserializer.parseStatistics', () {
    test('returns default statistics for null JSON', () {
      final stats = SettingsDeserializer.parseStatistics(null);

      expect(stats, equals(Statistics()));
    });

    test('returns parsed statistics for valid JSON', () {
      const rawJson =
          '{"fuelUsed":12.5,"distance":220.0,"refuelingConsumption":5.6,"range":480.0}';

      final stats = SettingsDeserializer.parseStatistics(rawJson);

      expect(stats.fuelUsed, 12.5);
      expect(stats.distance, 220.0);
      expect(stats.refuelingConsumption, 5.6);
      expect(stats.range, 480.0);
    });

    test('logs and falls back to defaults for invalid JSON', () {
      final messages = <String>[];

      final stats = SettingsDeserializer.parseStatistics(
        '{not-json}',
        onError: messages.add,
      );

      expect(stats, equals(Statistics()));
      expect(messages, hasLength(1));
      expect(messages.first, contains('invalid JSON'));
    });
  });
}
