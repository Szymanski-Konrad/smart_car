import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_background/flutter_background.dart';
import 'package:flutter_bluetooth_classic_serial/flutter_bluetooth_classic.dart';
import 'package:smart_car_old/app/resources/configs.dart';
import 'package:smart_car_old/services/bluetooth_debug_logger.dart';
import 'package:smart_car_old/services/raw_obd_capture.dart';
import 'package:smart_car_old/utils/bluetooth_permissions.dart';
import 'package:smart_car_old/utils/logger.dart';
import 'package:smart_car_old/utils/obd_line_ending.dart';

/// How long to wait for the native Bluetooth socket handshake before giving up.
const _kConnectTimeout = Duration(seconds: 15);

/// How long to scan for BT devices before deciding the target is out of range.
const _kDiscoveryTimeout = Duration(seconds: 10);

enum BTConnectionPhase { disconnected, connecting, connected, error }

/// Immutable connection state exposed to the UI and session logic.
class BTConnectionSnapshot {
  const BTConnectionSnapshot({
    this.phase = BTConnectionPhase.disconnected,
    this.address,
    this.message,
  });

  final BTConnectionPhase phase;
  final String? address;
  final String? message;

  bool get isConnected => phase == BTConnectionPhase.connected;
}

class BTConnection {
  BTConnection._privateConstructor({
    FlutterBluetoothClassic? bluetooth,
    BluetoothDebugLogger? logger,
    Future<bool> Function()? ensurePermissions,
    Future<void> Function()? initializeBackground,
    Duration connectTimeout = _kConnectTimeout,
  }) : _bluetooth = bluetooth ?? FlutterBluetoothClassic(),
       _log = logger ?? BluetoothDebugLogger.instance,
       _ensurePermissions =
           ensurePermissions ?? BluetoothPermissions.ensureGranted,
       _initializeBackground = initializeBackground,
       _connectTimeout = connectTimeout {
    _connectionSubscription = _bluetooth.onConnectionChanged.listen(
      _handleConnectionChanged,
      onError: _handleConnectionStreamError,
    );
  }

  factory BTConnection() {
    return _instance;
  }

  @visibleForTesting
  factory BTConnection.forTesting({
    required FlutterBluetoothClassic bluetooth,
    required BluetoothDebugLogger logger,
    Future<bool> Function()? ensurePermissions,
    Future<void> Function()? initializeBackground,
    Duration connectTimeout = _kConnectTimeout,
  }) {
    return BTConnection._privateConstructor(
      bluetooth: bluetooth,
      logger: logger,
      ensurePermissions: ensurePermissions,
      initializeBackground: initializeBackground,
      connectTimeout: connectTimeout,
    );
  }

  static final BTConnection _instance = BTConnection._privateConstructor();

  final BluetoothDebugLogger _log;
  final FlutterBluetoothClassic _bluetooth;
  final Future<bool> Function() _ensurePermissions;
  final Future<void> Function()? _initializeBackground;
  final Duration _connectTimeout;

  final ValueNotifier<BTConnectionSnapshot> connectionState =
      ValueNotifier<BTConnectionSnapshot>(const BTConnectionSnapshot());

  StreamSubscription<BluetoothConnectionState>? _connectionSubscription;
  StreamSubscription<BluetoothData>? _dataSubscription;
  Completer<bool>? _pendingConnection;
  String? _connectingAddress;
  String? _pendingFailureReason;
  bool _connectInProgress = false;
  bool _suppressDisconnectCallback = false;
  VoidCallback? _onSuccess;
  VoidCallback? _onError;
  Function(Uint8List)? _onData;

  bool get isConnected => connectionState.value.isConnected;

  String? get connectedAddress => connectionState.value.address;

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
  /// target to appear, then stops discovery. Resolves early as soon as the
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

      Future.delayed(_kDiscoveryTimeout, () {
        if (!completer.isCompleted) {
          _log.error(
            'Skanowanie zakończone: urządzenie $address nie znalezione',
          );
          completer.complete(false);
        }
      });

      return await completer.future;
    } catch (e) {
      // Discovery API not available – let connect attempt proceed.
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

  /// Connects to [address] and resolves only after the plugin reports that the
  /// native Bluetooth socket is actually connected.
  Future<bool> connect({
    required String? address,
    VoidCallback? onSuccess,
    VoidCallback? onError,
    Function(Uint8List)? onData,
  }) async {
    if (address == null || address.isEmpty) {
      return await _failConnection('brak adresu urządzenia', onError: onError);
    }

    if (isConnected && _sameAddress(connectedAddress, address)) {
      _onData = onData;
      _onSuccess = onSuccess;
      _onError = onError;
      onSuccess?.call();
      return true;
    }

    if (_connectInProgress) {
      _log.error('Połączenie Bluetooth jest już w trakcie nawiązywania');
      return false;
    }

    if (isConnected) {
      await close();
    }

    _onData = onData;
    _onSuccess = onSuccess;
    _onError = onError;
    _suppressDisconnectCallback = false;
    _pendingFailureReason = null;
    _connectInProgress = true;
    _connectingAddress = address;
    _pendingConnection = Completer<bool>();
    _setPhase(BTConnectionPhase.connecting, address);
    _log.connectionAttempt(address);

    try {
      if (!await _ensurePermissions()) {
        return await _failConnection('brak uprawnień Bluetooth');
      }

      final paired = await isDevicePaired(address);
      if (!paired) {
        return await _failConnection(
          'urządzenie nie jest sparowane ($address)',
        );
      }

      // The plugin's connect() only starts an asynchronous native task. Its
      // boolean result is not proof that the socket is ready.
      unawaited(_initiateConnection(address));

      final connected = await _pendingConnection!.future.timeout(
        _connectTimeout,
        onTimeout: () => false,
      );

      if (!connected || !isConnected) {
        return await _failConnection(
          _pendingFailureReason ?? 'brak odpowiedzi urządzenia ($address)',
        );
      }

      await _subscribeToData();
      await _initBackgroundWorking();

      if (!isConnected) {
        return await _failConnection('połączenie zostało przerwane');
      }

      _log.connectionSuccess(address);
      final success = _onSuccess;
      _onSuccess = null;
      success?.call();
      return true;
    } catch (e) {
      Logger.logToFile('Cannot connect, exception occurred: $e');
      return await _failConnection('wyjątek: $e');
    }
  }

  Future<void> _initiateConnection(String address) async {
    try {
      final started = await _bluetooth.connect(address);
      if (!started && _connectInProgress) {
        _pendingFailureReason = 'plugin Bluetooth nie rozpoczął połączenia';
        _pendingConnection?.completeIfPending(false);
      }
    } catch (e) {
      if (_connectInProgress) {
        _pendingFailureReason = 'wyjątek: $e';
        _pendingConnection?.completeIfPending(false);
      }
    }
  }

  void _handleConnectionChanged(BluetoothConnectionState state) {
    final eventAddress = state.deviceAddress;

    if (state.isConnected) {
      if (_connectInProgress &&
          !_sameAddress(_connectingAddress, eventAddress)) {
        return;
      }

      final wasConnecting = _connectInProgress;
      _connectInProgress = false;
      _connectingAddress = null;
      _pendingFailureReason = null;
      _setPhase(BTConnectionPhase.connected, eventAddress);
      if (wasConnecting) {
        _pendingConnection?.completeIfPending(true);
      }
      return;
    }

    if (_suppressDisconnectCallback) return;

    if (_connectInProgress) {
      if (_sameAddress(_connectingAddress, eventAddress)) {
        _pendingFailureReason = state.status;
        _pendingConnection?.completeIfPending(false);
      }
      return;
    }

    if (isConnected) {
      _handleUnexpectedDisconnect(state.status, address: eventAddress);
    }
  }

  void _handleConnectionStreamError(Object error) {
    if (_suppressDisconnectCallback) return;
    if (_connectInProgress) {
      _pendingFailureReason = 'błąd strumienia połączenia: $error';
      _pendingConnection?.completeIfPending(false);
      return;
    }
    _handleUnexpectedDisconnect('błąd strumienia połączenia: $error');
  }

  void _handleUnexpectedDisconnect(String reason, {String? address}) {
    _setPhase(BTConnectionPhase.error, address ?? connectedAddress, reason);
    _onSuccess = null;
    final callback = _onError;
    _onError = null;
    unawaited(_dataSubscription?.cancel() ?? Future<void>.value());
    _dataSubscription = null;
    callback?.call();
  }

  Future<bool> _failConnection(String reason, {VoidCallback? onError}) async {
    final callback = onError ?? _onError;
    final failedAddress = _connectingAddress ?? connectedAddress;
    _onError = null;
    _onSuccess = null;
    _connectInProgress = false;
    _connectingAddress = null;
    _pendingConnection?.completeIfPending(false);
    _pendingConnection = null;
    _setPhase(BTConnectionPhase.error, failedAddress, reason);
    _log.connectionFailed(reason);

    // Cancel a native connect task that may still be running after a timeout.
    try {
      await _bluetooth.disconnect();
    } catch (_) {
      // The original connection error is more useful to the user.
    }

    callback?.call();
    return false;
  }

  /// Replaces the active session's data callback without reconnecting.
  void setDataHandler(Function(Uint8List)? onData) {
    _onData = onData;
  }

  Future<bool> sendCommand(String command, {Function(String)? onError}) async {
    if (command.isEmpty) return false;

    if (!isConnected) {
      const error = 'NOT_CONNECTED: urządzenie OBD II nie jest połączone';
      _log.error('Nie wysłano "$command": $error');
      onError?.call(error);
      return false;
    }

    final payload = '$command${ObdLineEndingSettings.current.value}';
    try {
      final sent = await _bluetooth.sendString(payload);
      if (!sent) {
        const error = 'SEND_FAILED: plugin Bluetooth nie wysłał danych';
        _log.error('Nie wysłano "$command": $error');
        onError?.call(error);
        return false;
      }

      _log.commandSent(command);
      RawObdCapture.instance.logTx(payload);
      return true;
    } catch (e) {
      final error = e.toString();
      _log.error('Błąd wysyłania komendy "$command": $error');
      onError?.call(error);
      return false;
    }
  }

  Future<void> close() async {
    _suppressDisconnectCallback = true;
    _connectInProgress = false;
    _connectingAddress = null;
    _pendingFailureReason = null;
    _pendingConnection?.completeIfPending(false);
    _pendingConnection = null;
    _onSuccess = null;
    _onError = null;
    _onData = null;
    _setPhase(BTConnectionPhase.disconnected, null);

    if (FlutterBackground.isBackgroundExecutionEnabled) {
      await FlutterBackground.disableBackgroundExecution();
    }

    await _dataSubscription?.cancel();
    _dataSubscription = null;
    await _bluetooth.disconnect();
    _log.disconnected();
  }

  Future<void> _subscribeToData() async {
    await _dataSubscription?.cancel();
    _dataSubscription = _bluetooth.onDataReceived.listen(
      (data) {
        RawObdCapture.instance.logRx(String.fromCharCodes(data.data));
        final bytes = Uint8List.fromList(data.data);
        _log.dataReceived(_formatReceivedData(bytes));
        _onData?.call(bytes);
      },
      onError: (Object e) {
        _log.error('Strumień danych Bluetooth zakończył się błędem: $e');
        _handleUnexpectedDisconnect('błąd strumienia danych: $e');
      },
      cancelOnError: true,
    );
  }

  Future<void> _initBackgroundWorking() async {
    if (_initializeBackground != null) {
      await _initializeBackground();
      return;
    }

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

  void _setPhase(BTConnectionPhase phase, String? address, [String? message]) {
    final current = connectionState.value;
    if (current.phase == phase &&
        current.address == address &&
        current.message == message) {
      return;
    }
    connectionState.value = BTConnectionSnapshot(
      phase: phase,
      address: address,
      message: message,
    );
  }

  bool _sameAddress(String? left, String? right) {
    if (left == null || right == null) return false;
    return left.toLowerCase() == right.toLowerCase();
  }

  /// Cancels listeners owned by this connection. The app singleton normally
  /// lives for the whole process; tests use this to release fake streams.
  @visibleForTesting
  Future<void> dispose() async {
    await _connectionSubscription?.cancel();
    await _dataSubscription?.cancel();
    _connectionSubscription = null;
    _dataSubscription = null;
  }

  /// Formats raw Bluetooth data for the debug log.
  String _formatReceivedData(Uint8List data) {
    final ascii = String.fromCharCodes(data).split('').map((char) {
      final code = char.codeUnitAt(0);
      return code >= 32 && code <= 126 ? char : '.';
    }).join();
    final hex = data.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    return '$ascii  [HEX: $hex]';
  }
}

extension on Completer<bool> {
  void completeIfPending(bool value) {
    if (!isCompleted) complete(value);
  }
}
