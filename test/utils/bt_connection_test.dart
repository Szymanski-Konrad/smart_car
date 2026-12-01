import 'dart:async';

import 'package:flutter_bluetooth_classic_serial/flutter_bluetooth_classic.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_car_old/services/bluetooth_debug_logger.dart';
import 'package:smart_car_old/utils/bt_connection.dart';

class FakeBluetooth implements FlutterBluetoothClassic {
  FakeBluetooth({this.connectResult = true, this.sendResult = true});

  final bool connectResult;
  bool sendResult;

  final connectionController =
      StreamController<BluetoothConnectionState>.broadcast();
  final dataController = StreamController<BluetoothData>.broadcast();

  final List<String> sentPayloads = <String>[];
  int disconnectCalls = 0;

  @override
  Stream<BluetoothConnectionState> get onConnectionChanged =>
      connectionController.stream;

  @override
  Stream<BluetoothData> get onDataReceived => dataController.stream;

  @override
  Future<List<BluetoothDevice>> getPairedDevices() async => <BluetoothDevice>[
    BluetoothDevice(name: 'OBD', address: 'AA:BB:CC:DD:EE:FF', paired: true),
  ];

  @override
  Future<bool> connect(String address) async => connectResult;

  @override
  Future<bool> disconnect() async {
    disconnectCalls++;
    return true;
  }

  @override
  Future<bool> sendString(String message) async {
    sentPayloads.add(message);
    return sendResult;
  }

  void emitConnected(String address) {
    connectionController.add(
      BluetoothConnectionState(
        isConnected: true,
        deviceAddress: address,
        status: 'CONNECTED',
      ),
    );
  }

  void emitDisconnected(String address, {String status = 'DISCONNECTED'}) {
    connectionController.add(
      BluetoothConnectionState(
        isConnected: false,
        deviceAddress: address,
        status: status,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const address = 'AA:BB:CC:DD:EE:FF';

  BTConnection createConnection(
    FakeBluetooth bluetooth, {
    Duration connectTimeout = const Duration(milliseconds: 200),
  }) {
    BluetoothDebugLogger.instance.entries.value = <BtLogEntry>[];
    return BTConnection.forTesting(
      bluetooth: bluetooth,
      logger: BluetoothDebugLogger.instance,
      ensurePermissions: () async => true,
      initializeBackground: () async {},
      connectTimeout: connectTimeout,
    );
  }

  test(
    'connect waits for real socket event before reporting success',
    () async {
      final bluetooth = FakeBluetooth();
      final bt = createConnection(bluetooth);
      addTearDown(bt.dispose);
      var successCalls = 0;

      final connecting = bt.connect(
        address: address,
        onSuccess: () => successCalls++,
      );

      // The plugin returned true, but the native socket is not ready yet.
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(bt.isConnected, isFalse);
      expect(successCalls, 0);

      bluetooth.emitConnected(address);
      expect(await connecting, isTrue);
      expect(bt.isConnected, isTrue);
      expect(bt.connectionState.value.phase, BTConnectionPhase.connected);
      expect(successCalls, 1);
    },
  );

  test('false connection event fails immediately with its status', () async {
    final bluetooth = FakeBluetooth();
    final bt = createConnection(bluetooth);
    addTearDown(bt.dispose);
    final errors = <String?>[];

    final connecting = bt.connect(
      address: address,
      onError: () => errors.add(bt.connectionState.value.message),
    );

    bluetooth.emitDisconnected(address, status: 'ERROR: permission denied');
    expect(await connecting, isFalse);
    expect(bt.isConnected, isFalse);
    expect(bt.connectionState.value.phase, BTConnectionPhase.error);
    expect(errors, <String?>['ERROR: permission denied']);
    expect(bluetooth.disconnectCalls, greaterThanOrEqualTo(1));
  });

  test('connect times out when no socket event arrives', () async {
    final bluetooth = FakeBluetooth();
    final bt = createConnection(
      bluetooth,
      connectTimeout: const Duration(milliseconds: 40),
    );
    addTearDown(bt.dispose);
    var errorCalls = 0;

    final connected = await bt.connect(
      address: address,
      onError: () => errorCalls++,
    );

    expect(connected, isFalse);
    expect(bt.connectionState.value.phase, BTConnectionPhase.error);
    expect(errorCalls, 1);
  });

  test('sendCommand refuses to send before a real connection', () async {
    final bluetooth = FakeBluetooth();
    final bt = createConnection(bluetooth);
    addTearDown(bt.dispose);
    final errors = <String>[];

    final sent = await bt.sendCommand('0100', onError: errors.add);

    expect(sent, isFalse);
    expect(errors.single, contains('NOT_CONNECTED'));
    expect(bluetooth.sentPayloads, isEmpty);
    expect(
      BluetoothDebugLogger.instance.entries.value.where(
        (entry) => entry.level == BtLogLevel.sent,
      ),
      isEmpty,
    );
  });

  test('sendCommand logs SENT only after a successful plugin send', () async {
    final bluetooth = FakeBluetooth();
    final bt = createConnection(bluetooth);
    addTearDown(bt.dispose);

    final connecting = bt.connect(address: address);
    bluetooth.emitConnected(address);
    expect(await connecting, isTrue);

    expect(await bt.sendCommand('010C'), isTrue);
    expect(bluetooth.sentPayloads, hasLength(1));
    expect(bluetooth.sentPayloads.single, startsWith('010C'));
    expect(
      BluetoothDebugLogger.instance.entries.value
          .where((entry) => entry.level == BtLogLevel.sent)
          .map((entry) => entry.message),
      contains('010C'),
    );

    bluetooth.sendResult = false;
    final errors = <String>[];
    expect(await bt.sendCommand('010D', onError: errors.add), isFalse);
    expect(errors.single, contains('SEND_FAILED'));
    expect(
      BluetoothDebugLogger.instance.entries.value
          .where((entry) => entry.level == BtLogLevel.sent)
          .map((entry) => entry.message),
      isNot(contains('010D')),
    );
  });

  test('unexpected disconnect reports the error once', () async {
    final bluetooth = FakeBluetooth();
    final bt = createConnection(bluetooth);
    addTearDown(bt.dispose);
    var errorCalls = 0;

    final connecting = bt.connect(
      address: address,
      onError: () => errorCalls++,
    );
    bluetooth.emitConnected(address);
    expect(await connecting, isTrue);

    bluetooth.emitDisconnected(address, status: 'ERROR: socket closed');
    await Future<void>.delayed(Duration.zero);
    expect(bt.isConnected, isFalse);
    expect(bt.connectionState.value.phase, BTConnectionPhase.error);
    expect(errorCalls, 1);

    bluetooth.emitDisconnected(address, status: 'ERROR: repeated');
    await Future<void>.delayed(Duration.zero);
    expect(errorCalls, 1);
  });
}
