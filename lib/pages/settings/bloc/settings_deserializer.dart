import 'dart:convert';

import 'package:smart_car_old/models/settings.dart';
import 'package:smart_car_old/models/statistics.dart';

abstract class SettingsDeserializer {
  static Settings parseSettings(
    String? rawJson, {
    required List<String> localFiles,
    void Function(String message)? onError,
  }) {
    Settings settings = Settings();

    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        settings = Settings.fromJson(jsonDecode(rawJson));
      } catch (e) {
        onError?.call('SettingsDeserializer.parseSettings: invalid JSON: $e');
      }
    }

    if (!localFiles.contains(settings.selectedJson) && localFiles.isNotEmpty) {
      settings = settings.copyWith(selectedJson: localFiles.first);
    }

    return settings;
  }

  static Statistics parseStatistics(
    String? rawJson, {
    void Function(String message)? onError,
  }) {
    Statistics stats = Statistics();

    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        stats = Statistics.fromJson(jsonDecode(rawJson));
      } catch (e) {
        onError
            ?.call('SettingsDeserializer.parseStatistics: invalid JSON: $e');
      }
    }

    return stats;
  }
}
