import 'dart:io';

import 'package:permission_handler/permission_handler.dart';
import 'package:smart_car_old/utils/logger.dart';

/// Runtime permission handling for the Bluetooth Classic plugin.
///
/// The Bluetooth Classic plugin requests its own permissions on Android, but
/// the very first API call fails with `PERMISSION_DENIED` while the dialog is
/// shown. Requesting the permissions up front avoids that first-call failure.
abstract final class BluetoothPermissions {
  /// Requests the "Nearby devices" permissions needed to read bonded devices
  /// and connect to an OBD adapter.
  ///
  /// On Android 11 and older the plugin falls back to location permissions,
  /// which these map to in `permission_handler`. Returns `true` when the app
  /// can proceed with Bluetooth operations.
  static Future<bool> ensureGranted() async {
    if (!Platform.isAndroid) return true;

    final statuses = await <Permission>[
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();

    final granted = statuses.values.every((status) => status.isGranted);
    if (!granted) {
      Logger.logToFile('Bluetooth permissions denied: $statuses');
    }
    return granted;
  }
}
