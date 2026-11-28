import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_background/flutter_background.dart';
import 'package:flutter_bluetooth_classic_serial/flutter_bluetooth_classic.dart';
import 'package:smart_car_old/app/resources/configs.dart';
import 'package:smart_car_old/services/bluetooth_debug_logger.dart';
import 'package:smart_car_old/services/raw_obd_capture.dart';
import 'package:smart_car_old/utils/bluetooth_permissions.dart';
import 'package:smart_car_old/utils/logger.dart';
import 'package:smart_car_old/utils/obd_line_ending.dart';

/// How long to wait for the BT connect handshake before giving up.
const _kConnectTimeout = Duration(seconds: 8);

/// How long to scan for BT devices before deciding the target is out of range.
const _kDiscoveryTimeout = Duration(seconds: 10);

class BTConnection {
  BTConnection._privateConstructor();
  static final BTConnection _instance = BTConnection._privateConstructor();

  factory BTConnection() {
    return _instance;
  }

  final BluetoothDebugLogger _log = BluetoothDebugLogger.instance;
  final FlutterBluetoothClassic _bluetooth = FlutterBluetoothClassic();
  StreamSubscription<BluetoothData>? _dataSubscription;

  /// Returns true when [address] is still in the device's bonded/paired list.
  /// This is an instant check that does NOT require a discovery scan.
  Future<bool> isDevicePaired(String address) async {
    try {
      final paired = await _bluetooth.getPairedDevices();
      final found = paired.any(
        (d) => d.address.toLowerCase() == address.toLowerCase(),
      );
      _log.info(
        'Sprawdzanie listy sparowanych urządzeń: $address -> '
        '${found ? 'znaleziono' : 'NIE znaleziono'} (${paired.length} urządzeń)',
      );
      return found;
    } catch (e) {
      // If we can't read the list, allow the connect attempt to proceed.
      _log.error('Nie udało się odczytać listy sparowanych urządzeń: $e');
      return true;
    }
  }

  /// Returns true when [address] is visible in a Bluetooth discovery scan,
  /// meaning the device is powered on and within radio range.
  ///
  /// Starts a device discovery, waits up to [_kDiscoveryTimeout] for the
  /// target to appear, then stops discovery.  Resolves early as soon as the
  /// device is found so typical checks finish well under the timeout.
  Future<bool> isDeviceInRange(String address) async {
    final target = address.toLowerCase();
    StreamSubscription<BluetoothDevice>? sub;
    final completer = Completer<bool>();

    try {
      _log.info('Rozpoczynam skanowanie Bluetooth w poszukiwaniu $address');
      await _bluetooth.startDiscovery();

      sub = _bluetooth.onDeviceDiscovered.listen((device) {
        if (device.address.toLowerCase() == target && !completer.isCompleted) {
          _log.info(
            'Znaleziono urządzenie w zasięgu: ${device.name} (${device.address})',
          );
          completer.complete(true);
        }
      });

      // Resolve false after timeout
      Future.delayed(_kDiscoveryTimeout, () {
        if (!completer.isCompleted) {
          _log.error('Skanowanie zakończone: urządzenie $address nie znalezione');
          completer.complete(false);
        }
      });

      return await completer.future;
    } catch (e) {
      // Discovery API not available – let connect attempt proceed
      _log.error('Błąd skanowania Bluetooth: $e');
      return true;
    } finally {
      await sub?.cancel();
      try {
        await _bluetooth.stopDiscovery();
      } catch (e) {
        Logger.logToFile('stopDiscovery failed: $e');
        _log.error('Nie udało się zatrzymać skanowania: $e');
      }
    }
  }

  Future<void> connect({
    required String? address,
    VoidCallback? onSuccess,
    VoidCallback? onError,
    Function(Uint8List)? onData,
  }) async {
    if (address == null || address.isEmpty) {
      _log.connectionFailed('brak adresu urządzenia');
      onError?.call();
      return;
    }

    _log.connectionAttempt(address);

    try {
      // Request runtime permissions before any Bluetooth API call – the plugin
      // rejects the first call with PERMISSION_DENIED while its dialog is shown.
      if (!await BluetoothPermissions.ensureGranted()) {
        _log.connectionFailed('brak uprawnień Bluetooth');
        onError?.call();
        return;
      }

      // Pair-list check: fast path to detect unpaired / forgotten devices
      final paired = await isDevicePaired(address);
      if (!paired) {
        _log.connectionFailed('urządzenie nie jest sparowane ($address)');
        onError?.call();
        return;
      }

      // Attempt connection with a hard timeout so we fail fast when the
      // device is powered off or out of Bluetooth range.
      final connected = await _bluetooth
          .connect(address)
          .timeout(_kConnectTimeout, onTimeout: () => false);

      if (!connected) {
        _log.connectionFailed('brak odpowiedzi urządzenia ($address)');
        onError?.call();
        return;
      }

      _log.connectionSuccess(address);

      _dataSubscription?.cancel();
      _dataSubscription = _bluetooth.onDataReceived.listen(
        (data) {
          // Zapisujemy dosłowny chunk z adaptera — bez składania ramek.
          RawObdCapture.instance.logRx(String.fromCharCodes(data.data));
          final bytes = Uint8List.fromList(data.data);
          _log.dataReceived(_formatReceivedData(bytes));
          onData?.call(bytes);
        },
        onError: (e) {
          // BT stream dropped mid-session — treat the same as a connection error
          _log.error('Strumień danych Bluetooth zakończył się błędem: $e');
          onError?.call();
        },
        cancelOnError: true,
      );

      await _initBackgroundWorking();
      onSuccess?.call();
    } catch (e) {
      Logger.logToFile('Cannot connect, exception occurred: $e');
      _log.connectionFailed('wyjątek: $e');
      onError?.call();
    }
  }

  Future<void> sendCommand(String command, {Function(String)? onError}) async {
    if (command.isEmpty) return;

    _log.commandSent(command);
    final String payload =
        '$command${ObdLineEndingSettings.current.value}';
    RawObdCapture.instance.logTx(payload);
    try {
      await _bluetooth.sendString(payload);
    } catch (e) {
      _log.error('Błąd wysyłania komendy "$command": $e');
      onError?.call(e.toString());
    }
  }

  Future<void> close() async {
    if (FlutterBackground.isBackgroundExecutionEnabled) {
      await FlutterBackground.disableBackgroundExecution();
    }

    await _dataSubscription?.cancel();
    _dataSubscription = null;
    await _bluetooth.disconnect();
    _log.disconnected();
  }

  Future<void> _initBackgroundWorking() async {
    final hasPermissions = await FlutterBackground.initialize(
      androidConfig: Configs.backgroundConfig,
    );
    if (hasPermissions) {
      await FlutterBackground.enableBackgroundExecution();
      _log.info('Praca w tle włączona');
    } else {
      _log.info('Brak uprawnień do pracy w tle', source: 'APP');
    }
  }

  /// Formatuje surowe dane z Bluetooth do postaci czytelnej w logu.
  String _formatReceivedData(Uint8List data) {
    final ascii = String.fromCharCodes(data)
        .split('')
        .map((char) {
          final code = char.codeUnitAt(0);
          return code >= 32 && code <= 126 ? char : '.';
        })
        .join();
    final hex = data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    return '$ascii  [HEX: $hex]';
  }
}
