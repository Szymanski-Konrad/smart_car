import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Wynik jednorazowej prośby o uprawnienia do automatycznej rejestracji jazdy.
class ObdAutoPermissionResult {
  const ObdAutoPermissionResult({
    required this.allGranted,
    required this.needsBatteryExemption,
  });

  final bool allGranted;
  final bool needsBatteryExemption;
}

/// Most Dart ↔ natywny serwis OBD (Android).
///
/// Serwis natywny posiada gniazdo Bluetooth, wykrywa jazdę i zapisuje
/// przejazdy. Flutter otrzymuje tylko wysokopoziomowe snapshoty oraz
/// informację o zakończeniu przejazdu — dzięki temu logika PID-ów, oceniania
/// jazdy i UI zostaje w Dartcie.
class ObdAutoService {
  ObdAutoService._();

  static const MethodChannel _permissions = MethodChannel(
    'com.smart.smart_car/auto_permissions',
  );
  static const MethodChannel _control = MethodChannel(
    'com.smart.smart_car/obd_control',
  );
  static const EventChannel _events = EventChannel(
    'com.smart.smart_car/obd_snapshots',
  );

  /// True, gdy wykrywanie jazdy zostało włączone (Android).
  static bool autoModeEnabled = false;

  /// Ostatni snapshot z serwisu (użyty m.in. przez `replayFromPath`).
  static Map<String, dynamic>? lastSnapshot;
  static String? lastDeviceAddress;

  static bool get isSupported => Platform.isAndroid;

  static Stream<Map<String, dynamic>> get snapshots {
    if (!isSupported) return const Stream<Map<String, dynamic>>.empty();
    return _events.receiveBroadcastStream().map((dynamic event) {
      final map = Map<String, dynamic>.from(event as Map);
      lastSnapshot = map;
      lastDeviceAddress = map['deviceAddress'] as String? ?? lastDeviceAddress;
      return map;
    });
  }

  static Future<ObdAutoPermissionResult> ensurePermissions() async {
    if (!isSupported) {
      return const ObdAutoPermissionResult(
        allGranted: true,
        needsBatteryExemption: false,
      );
    }
    try {
      final result = await _permissions.invokeMapMethod<String, dynamic>(
        'ensurePermissions',
      );
      return ObdAutoPermissionResult(
        allGranted: result?['allGranted'] as bool? ?? false,
        needsBatteryExemption:
            result?['needsBatteryExemption'] as bool? ?? false,
      );
    } on PlatformException {
      return const ObdAutoPermissionResult(
        allGranted: false,
        needsBatteryExemption: false,
      );
    }
  }

  static Future<bool> enableDrivingDetection() async {
    if (!isSupported) return false;
    try {
      final enabled =
          await _permissions.invokeMethod<bool>('enableDrivingDetection') ??
          false;
      autoModeEnabled = enabled;
      return enabled;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isServiceRunning() async {
    if (!isSupported) return false;
    try {
      return await _permissions.invokeMethod<bool>('isServiceRunning') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> needsBatteryExemption() async {
    if (!isSupported) return false;
    try {
      return await _permissions.invokeMethod<bool>('needsBatteryExemption') ??
          false;
    } on PlatformException {
      return false;
    }
  }

  /// Opens the system dialog asking the user to exempt the app from battery
  /// optimisation — without this Android can kill the recorder in the pocket.
  static Future<bool> requestBatteryExemption() async {
    if (!isSupported) return false;
    try {
      return await _permissions.invokeMethod<bool>('requestBatteryExemption') ??
          false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> start() async {
    if (!isSupported) return;
    try {
      await _control.invokeMethod<void>('start');
    } on PlatformException {
      // Serwis i tak zostanie uruchomiony przez wykrywanie jazdy.
    }
  }

  static Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _control.invokeMethod<void>('stop');
    } on PlatformException {
      // Ignorujemy — UI i tak kończy sesję lokalnie.
    }
  }
}
