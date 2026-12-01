import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:latlong2/latlong.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'package:location/location.dart';
import 'package:ml_algo/ml_algo.dart';
import 'package:ml_dataframe/ml_dataframe.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/navigation/navigation.dart';
import 'package:smart_car_old/app/resources/alerts.dart';
import 'package:smart_car_old/app/resources/constants.dart';
import 'package:smart_car_old/app/resources/pids.dart';
import 'package:smart_car_old/app/resources/strings.dart';
import 'package:smart_car_old/features/alert_center/alert_center.dart';
import 'package:smart_car_old/features/trip_score/trip_dataset_model.dart';
import 'package:smart_car_old/features/driver_profile/driver_profile.dart';
import 'package:smart_car_old/features/trip_analysis/driving_style_scorer.dart';
import 'package:smart_car_old/features/trip_analysis/insight_engine.dart';
import 'package:smart_car_old/features/trip_analysis/route_classifier.dart';
import 'package:smart_car_old/features/trip_analysis/trip_analysis.dart';
import 'package:smart_car_old/features/mode22_scanner/mode22_scan_cubit.dart';
import 'package:smart_car_old/models/commands/mode22/mode22_obd_command.dart';
import 'package:smart_car_old/models/settings.dart';
import 'package:smart_car_old/models/trip_score_model.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_state.dart';
import 'package:smart_car_old/pages/live_data/domain/auto_event_coordinator.dart';
import 'package:smart_car_old/pages/live_data/domain/command_send_error_policy.dart';
import 'package:smart_car_old/pages/live_data/domain/connection_lifecycle.dart';
import 'package:smart_car_old/pages/live_data/domain/connection_side_effects.dart';
import 'package:smart_car_old/pages/live_data/model/abstract_commands/obd_command.dart';
import 'package:smart_car_old/pages/live_data/model/battery_voltage_command.dart';
import 'package:smart_car_old/pages/live_data/model/commands/check_commands/check_pids_command.dart';
import 'package:smart_car_old/pages/live_data/model/commands/check_commands/vin_command.dart';
import 'package:smart_car_old/pages/live_data/model/commands/pids_checker.dart';
import 'package:smart_car_old/pages/live_data/model/engine_load_command.dart';
import 'package:smart_car_old/pages/live_data/model/fuel_level_command.dart';
import 'package:smart_car_old/pages/live_data/model/fuel_system_status_command.dart';
import 'package:smart_car_old/models/commands/engine_fuel_rate_command.dart';
import 'package:smart_car_old/pages/live_data/model/maf_command.dart';
import 'package:smart_car_old/pages/live_data/model/map_command.dart';
import 'package:smart_car_old/pages/live_data/model/rpm_command.dart';
import 'package:smart_car_old/pages/live_data/model/speed_command.dart';
import 'package:smart_car_old/pages/live_data/model/test_data/test_command.dart';
import 'package:smart_car_old/pages/live_data/model/trip_record.dart';
import 'package:smart_car_old/services/android_auto_service.dart';
import 'package:smart_car_old/services/bluetooth_debug_logger.dart';
import 'package:smart_car_old/services/data_logger.dart';
import 'package:smart_car_old/services/local_data_store.dart';
import 'package:smart_car_old/services/obd_auto_service.dart';
import 'package:smart_car_old/services/trip_storage.dart';
import 'package:smart_car_old/utils/bt_connection.dart';
import 'package:smart_car_old/utils/list_extension.dart';
import 'package:smart_car_old/utils/location_helper.dart';
import 'package:smart_car_old/utils/logger.dart';
import 'package:smart_car_old/utils/obd_commands_extensions.dart';
import 'package:smart_car_old/utils/sensors_helper.dart';
import 'package:smart_car_old/utils/trip_files.dart';
import 'package:uuid/uuid.dart';

class LiveDataCubit extends Cubit<LiveDataState> {
  LiveDataCubit({
    required this.address,
    String? localFile,
    required double fuelPrice,
    required double tankSize,
    ConnectionSideEffects connectionSideEffects = const ConnectionSideEffects(),
  }) : _connectionSideEffects = connectionSideEffects,
       super(
         LiveDataState.init(
           localFile: localFile,
           fuelPrice: fuelPrice,
           tankSize: tankSize,
         ),
       ) {
    BTConnection().connectionState.addListener(_onBluetoothStateChanged);
    initialize();
  }

  final ConnectionSideEffects _connectionSideEffects;
  String? address;
  double? replayRpm;
  int _commandIndex = 0;
  List<TestCommand> testCommands = [];
  List<ObdCommand> commands = [];
  Queue<String> specialCommands = Queue();
  Queue<String> pidsQueue = Queue<String>();
  DateTime lastReciveCommandTime = DateTime.now();
  DateTime lastTestCommandTime = DateTime.now();

  // Alert debounce timestamps — one alert per category per 2 minutes max
  static const _alertCooldown = Duration(minutes: 2);
  DateTime? _lastVoltageAlertTime;
  DateTime? _lastCoolantAlertTime;
  DateTime? _lastHighRpmAlertTime;

  // Continuous high-RPM counter (seconds above upperRPMLimit)
  int _highRpmSeconds = 0;
  static const _highRpmAlertThresholdSeconds = 60;

  // PID polling priority — injects extra speed/RPM poll every N full cycles
  int _pollCycleCounter = 0;

  // Buffered sensor values — updated at sensor frequency, flushed to state once/sec
  double _sXAcc = 0, _sYAcc = 0, _sZAcc = 0, _sGForce = 0;
  double _sXGyro = 0, _sYGyro = 0, _sZGyro = 0;
  double _sBarometer = 0;

  // Previous G-force sample for jerk detection (delta > 0.3 g/s = jerk event)
  double _prevGForce = 0;

  // Idle OBD throttle: incremented each second speed == 0, reset when moving
  int _idleSeconds = 0;

  /// Optional Mode 22 scanner. Set this before calling [start] on it.
  /// When non-null, relevant ELM responses are forwarded automatically.
  Mode22ScanCubit? mode22Scanner;

  StreamSubscription<LocationData>? locationSub;
  StreamSubscription<UserAccelerometerEvent>? _accSubscription;
  StreamSubscription<GyroscopeEvent>? _gyroSubsription;
  StreamSubscription<BarometerEvent>? _barometerSubscription;
  StreamSubscription<String>? _autoEventSub;
  StreamSubscription<Map<String, dynamic>>? _nativeObdSub;
  Timer? _everySecondTimer;
  Timer? _everyMinuteTimer;
  final doubleRE = RegExp(r"-?(?:\d*\.)?\d+(?:[eE][+-]?\d+)?");

  void initialize() async {
    final ecoJson = await rootBundle.loadString('assets/models/ecoModel.json');
    final smoothJson = await rootBundle.loadString(
      'assets/models/smoothModel.json',
    );
    ecoModel = KnnRegressor.fromJson(ecoJson);
    smoothModel = KnnRegressor.fromJson(smoothJson);

    // Listen for events triggered from Android Auto UI.
    _autoEventSub = AndroidAutoService.autoEventStream.listen((event) {
      final decision = AutoEventCoordinator.decide(
        event: event,
        isRunning: state.isRunning,
        hasAddress: address != null,
      );

      switch (decision.action) {
        case AutoEventAction.none:
          return;
        case AutoEventAction.initConnection:
          init();
        case AutoEventAction.showConnectionError:
          AndroidAutoService.updateCarData(
            connectionError: decision.connectionError,
          );
      }
    });

    // Snapshots from the native always-on recorder. The service owns the OBD
    // socket while the phone is in the pocket; we only mirror the data here.
    _nativeObdSub = ObdAutoService.snapshots.listen(_onNativeObdEvent);
  }

  /// Handles events emitted by [ObdAutoService] (connected / snapshot /
  /// tripEnded / error).
  void _onNativeObdEvent(Map<String, dynamic> event) {
    if (isClosed) return;
    final type = event['type'] as String?;
    final data = event['data'];

    switch (type) {
      case 'connected':
        address ??= event['deviceAddress'] as String?;
        emit(
          state.copyWith(
            isConnecting: false,
            isConnectingError: false,
            isObdConnected: true,
            isRunning: true,
          ),
        );
      case 'snapshot':
        if (data is Map) {
          _applyNativeSnapshot(Map<String, dynamic>.from(data));
        }
      case 'tripEnded':
        unawaited(_onNativeTripEnded(event));
      case 'error':
        emit(
          state.copyWith(
            isConnectingError: true,
            isConnecting: false,
            isObdConnected: false,
          ),
        );
      default:
        break;
    }
  }

  /// Mirrors a native snapshot into the Flutter trip state and Android Auto.
  void _applyNativeSnapshot(Map<String, dynamic> data) {
    if (isClosed) return;
    final speed =
        (data['speed'] as num?)?.toInt() ??
        (ObdAutoService.lastSnapshot?['speed'] as num?)?.toInt() ??
        0;
    final rpm = (data['rpm'] as num?)?.toInt() ?? 0;
    final fuelLevel = (data['fuelLevel'] as num?)?.toDouble() ?? -1.0;
    final startFuel = (data['startFuelLvl'] as num?)?.toDouble() ?? -1.0;
    final distance = (data['distance'] as num?)?.toDouble() ?? 0.0;
    final usedFuel = (data['usedFuel'] as num?)?.toDouble() ?? 0.0;
    final idleUsedFuel = (data['idleUsedFuel'] as num?)?.toDouble() ?? 0.0;
    final instFuel = (data['instFuelConsumption'] as num?)?.toDouble() ?? 0.0;
    final avgFuel = (data['avgFuelConsumption'] as num?)?.toDouble() ?? 0.0;
    final tripSeconds = (data['tripSeconds'] as num?)?.toInt() ?? 0;
    final idleTripSeconds = (data['idleTripSeconds'] as num?)?.toInt() ?? 0;
    final urbanSeconds = (data['urbanSeconds'] as num?)?.toInt() ?? 0;
    final suburbanSeconds = (data['suburbanSeconds'] as num?)?.toInt() ?? 0;
    final highwaySeconds = (data['highwaySeconds'] as num?)?.toInt() ?? 0;

    final statusName = data['status'] as String?;
    final fuelStatus = statusName == null
        ? null
        : FuelSystemStatus.values.asNameMap()[statusName];

    final speedForStatus = speed > -1 ? speed : 0;
    TripStatus? tripStatus;
    final tripStatusName = data['tripStatus'] as String?;
    if (tripStatusName != null) {
      tripStatus = TripStatus.values.asNameMap()[tripStatusName];
    }
    tripStatus ??= speedForStatus <= 0
        ? TripStatus.idle
        : (fuelStatus == FuelSystemStatus.fuelCut
              ? TripStatus.savingFuel
              : TripStatus.driving);

    address ??= ObdAutoService.lastDeviceAddress;
    final record = state.tripRecord.copyWith(
      startFuelLvl: startFuel >= 0 ? startFuel : state.tripRecord.startFuelLvl,
      currentFuelLvl: fuelLevel >= 0
          ? fuelLevel
          : state.tripRecord.currentFuelLvl,
      instFuelConsumption: instFuel,
      usedFuel: usedFuel,
      idleUsedFuel: idleUsedFuel,
      distance: distance,
      currentSpeed: speed,
      tripStatus: tripStatus,
      idleTripSeconds: idleTripSeconds,
      tripSeconds: tripSeconds,
      urbanSeconds: urbanSeconds,
      suburbanSeconds: suburbanSeconds,
      highwaySeconds: highwaySeconds,
    );

    emit(
      state.copyWith(
        tripRecord: record,
        isRunning: true,
        isObdConnected: true,
        isConnecting: false,
        isConnectingError: false,
        fuelSystemStatus: fuelStatus ?? state.fuelSystemStatus,
      ),
    );

    AndroidAutoService.updateCarData(
      speed: speed,
      rpm: rpm,
      fuelLevel: fuelLevel >= 0 ? fuelLevel : null,
      instFuel: instFuel,
      avgFuel: avgFuel,
      tripDistance: distance,
      isConnected: true,
    );
  }

  /// Called when the native service has written the finished trip to disk.
  Future<void> _onNativeTripEnded(Map<String, dynamic> event) async {
    emit(state.copyWith(isTripClosing: true));

    final path = event['path'] as String?;
    if (path != null) {
      final savedTrip = await TripStorage.instance.loadTrip(path);
      final snapshots = savedTrip?.obdSnapshots;
      if (snapshots != null && snapshots.isNotEmpty) {
        _applyNativeSnapshot(snapshots.last.data);
      }
    }

    await DataLogger.instance.stopSession();
    final hasTrip = state.tripRecord.totalTripSeconds > 30;
    if (hasTrip) {
      await LocalDataStore.saveTripDataset(state.datasets);
      await generateTripSummary();
    }

    final fuelLevel = state.tripRecord.currentFuelLvl;
    if (fuelLevel >= 0) {
      GlobalBlocs.settings.updateLeftFuel(fuelLevel);
      GlobalBlocs.settings.updateStats(
        fuelLeft: fuelLevel,
        distance: state.tripRecord.distance,
        fuelUsed: state.tripRecord.totalFuelUsed,
      );
    }

    address = null;
    if (!isClosed) {
      emit(
        state.copyWith(
          isRunning: false,
          isObdConnected: false,
          isTripEnded: true,
          isTripClosing: false,
          isConnecting: false,
        ),
      );
    }
    // No automatic pop: with auto mode the phone is usually locked in a
    // pocket, so closing whatever screen happens to be open would be wrong.
  }

  KnnRegressor? ecoModel;
  KnnRegressor? smoothModel;

  /// Connects to the adapter and starts a live trip. Resolves only after the
  /// native socket is connected; callers must not navigate on `false`.
  Future<bool> createConnection({
    required String? newAddress,
    String? localFile,
    required double fuelPrice,
    required double tankSize,
    required bool isLocalMode,
  }) async {
    if (state.isRunning && state.isObdConnected) return true;

    // While the native recorder owns the socket, just surface its data.
    if (!isLocalMode && await ObdAutoService.isServiceRunning()) {
      address ??= ObdAutoService.lastDeviceAddress ?? newAddress;
      emit(
        state.copyWith(
          isRunning: true,
          isObdConnected: true,
          isConnecting: false,
          isConnectingError: false,
        ),
      );
      return true;
    }

    if (isLocalMode) {
      await BTConnection().close();
      address = null;
      _everyMinuteTimer?.cancel();
      _everySecondTimer?.cancel();
      reset();
      emit(
        LiveDataState.init(
          localFile: localFile,
          fuelPrice: fuelPrice,
          tankSize: tankSize,
        ),
      );
      init();
      return true;
    }

    final connected = await connectSelectedDevice(
      newAddress: newAddress,
      localFile: localFile,
      fuelPrice: fuelPrice,
      tankSize: tankSize,
    );
    if (!connected) return false;

    return startLiveTrip(
      localFile: localFile,
      fuelPrice: fuelPrice,
      tankSize: tankSize,
    );
  }

  /// Establishes the Bluetooth connection only. Does not start logging, GPS,
  /// timers or OBD polling — that is intentionally a separate action.
  Future<bool> connectSelectedDevice({
    required String? newAddress,
    String? localFile,
    required double fuelPrice,
    required double tankSize,
  }) async {
    if (newAddress == null || newAddress.isEmpty) {
      emit(
        state.copyWith(
          isConnecting: false,
          isObdConnected: false,
          isConnectingError: true,
          connectionError: Strings.noSelectedDevice,
        ),
      );
      return false;
    }

    if (await ObdAutoService.isServiceRunning()) {
      address ??= ObdAutoService.lastDeviceAddress ?? newAddress;
      emit(
        state.copyWith(
          isRunning: true,
          isObdConnected: true,
          isConnecting: false,
          isConnectingError: false,
          connectionError: null,
        ),
      );
      return true;
    }

    if (state.isRunning && state.isObdConnected) return true;

    final bt = BTConnection();
    if (bt.isConnected && _matchesAddress(bt.connectedAddress, newAddress)) {
      address = newAddress;
      emit(
        state.copyWith(
          isObdConnected: true,
          isConnecting: false,
          isConnectingError: false,
          connectionError: null,
        ),
      );
      return true;
    }

    if (bt.isConnected || address != null) {
      await bt.close();
    }

    address = newAddress;
    emit(
      LiveDataState.init(
        localFile: localFile,
        fuelPrice: fuelPrice,
        tankSize: tankSize,
      ).copyWith(isConnecting: true),
    );

    final connected = await bt.connect(
      address: newAddress,
      onError: _onConnectionError,
    );
    if (!connected && !state.isConnectingError) {
      _onConnectionError();
    }
    return connected;
  }

  /// Starts a live trip using an already confirmed connection.
  Future<bool> startLiveTrip({
    String? localFile,
    required double fuelPrice,
    required double tankSize,
  }) async {
    if (state.isLocalMode) return true;
    if (state.isRunning && state.isObdConnected) return true;

    if (await ObdAutoService.isServiceRunning()) {
      emit(
        state.copyWith(
          isRunning: true,
          isObdConnected: true,
          isConnecting: false,
          isConnectingError: false,
          connectionError: null,
        ),
      );
      return true;
    }

    final bt = BTConnection();
    if (!bt.isConnected ||
        address == null ||
        !_matchesAddress(bt.connectedAddress, address)) {
      emit(
        state.copyWith(
          isConnecting: false,
          isObdConnected: false,
          connectionError: Strings.connectionRequired,
        ),
      );
      return false;
    }

    bt.setDataHandler(_onDataReceived);
    emit(
      LiveDataState.init(
        localFile: localFile ?? state.localData,
        fuelPrice: fuelPrice,
        tankSize: tankSize,
      ).copyWith(isConnecting: true, isObdConnected: true),
    );
    await init();
    return true;
  }

  /// Closes an adapter connection that has not started a trip.
  Future<void> disconnectSelectedDevice() async {
    if (state.isRunning) {
      await closeConnection();
      return;
    }
    await BTConnection().close();
    address = null;
    if (!isClosed) {
      emit(
        state.copyWith(
          isConnecting: false,
          isObdConnected: false,
          isConnectingError: false,
          connectionError: null,
        ),
      );
    }
  }

  void _onBluetoothStateChanged() {
    if (isClosed) return;
    final snapshot = BTConnection().connectionState.value;

    switch (snapshot.phase) {
      case BTConnectionPhase.connecting:
        emit(
          state.copyWith(
            isConnecting: true,
            isObdConnected: false,
            isConnectingError: false,
            connectionError: null,
          ),
        );
      case BTConnectionPhase.connected:
        emit(
          state.copyWith(
            isObdConnected: true,
            isConnecting: false,
            isConnectingError: false,
            connectionError: null,
          ),
        );
      case BTConnectionPhase.disconnected:
        final wasConnected = state.isObdConnected;
        emit(state.copyWith(isObdConnected: false, isConnecting: false));
        if (wasConnected && !state.isTripClosing && !state.isLocalMode) {
          _onConnectionError();
        }
      case BTConnectionPhase.error:
        emit(
          state.copyWith(
            isObdConnected: false,
            isConnecting: false,
            connectionError: snapshot.message,
          ),
        );
        _onConnectionError();
    }
  }

  bool _matchesAddress(String? left, String? right) {
    if (left == null || right == null) return false;
    return left.toLowerCase() == right.toLowerCase();
  }

  // Reset variables
  void reset() {
    _commandIndex = 0;
    _pollCycleCounter = 0;
    _highRpmSeconds = 0;
    _lastVoltageAlertTime = null;
    _lastCoolantAlertTime = null;
    _lastHighRpmAlertTime = null;
    _prevGForce = 0;
    testCommands.clear();
    commands.clear();
    specialCommands.clear();
    pidsQueue.clear();
    locationSub?.cancel();
    _accSubscription?.cancel();
    _gyroSubsription?.cancel();
    _barometerSubscription?.cancel();
    _everyMinuteTimer?.cancel();
    _everySecondTimer?.cancel();
  }

  Future<void> closeConnection() async {
    reset();
    // Signal immediately so the home-screen button disappears at once
    emit(state.copyWith(isTripClosing: true));

    // The native service finalises and saves the trip; its `tripEnded` event
    // completes the UI flow, so don't run the Flutter motorOff path here.
    if (await ObdAutoService.isServiceRunning()) {
      await ObdAutoService.stop();
      return;
    }

    // immediate: true skips the 5-second goBackWithDelay — pops right away from live-data page
    await motorOff(immediate: true);
    address = null;
  }

  /// True only when the native OBD socket is confirmed connected.
  bool get isAlreadyConnected => state.isObdConnected;

  /// Called when the Bluetooth socket is connected and OBD setup can start.
  void _onSuccessfulConnection() {
    if (isClosed) return;
    emit(
      state.copyWith(
        isObdConnected: true,
        isConnecting: true,
        isConnectingError: false,
        isDisconnecting: false,
        connectionError: null,
      ),
    );
    BluetoothDebugLogger.instance.info(
      'Połączenie nawiązane — inicjalizacja OBD',
      source: 'OBD',
    );
    _connectionSideEffects.handleSuccessfulConnection(
      updateConnectionStatus: AndroidAutoService.updateCarData,
    );
    unawaited(initializeObd());
  }

  /// Called when occured some connection error
  void _onConnectionError() {
    // Guard against repeated calls (e.g. burst of NOT_CONNECTED send errors)
    if (ConnectionLifecycle.shouldIgnoreConnectionError(
      isConnectingError: state.isConnectingError,
      isTripClosing: state.isTripClosing,
    )) {
      return;
    }
    BluetoothDebugLogger.instance.error(
      'Utrata połączenia z OBD — kończenie przejazdu',
    );
    emit(
      state.copyWith(
        isConnectingError: true,
        isConnecting: false,
        isObdConnected: false,
      ),
    );
    if (ConnectionLifecycle.shouldStopTripAfterConnectionError(
      isRunning: state.isRunning,
      isLocalMode: state.isLocalMode,
    )) {
      unawaited(
        _connectionSideEffects.handleConnectionError(
          updateConnectionStatus: AndroidAutoService.updateCarData,
          shouldStopTrip: true,
          showDisconnectedAlert: () {
            AlertCenter.show(Alerts.tripEndedDisconnected());
          },
          stopTrip: () => motorOff(),
        ),
      );
      return;
    }

    unawaited(
      _connectionSideEffects.handleConnectionError(
        updateConnectionStatus: AndroidAutoService.updateCarData,
        shouldStopTrip: false,
        showDisconnectedAlert: () {},
        stopTrip: () async {},
      ),
    );
  }

  // Uses buffered sensor values — only emits on threshold crossing, not on every reading
  void checkGforce() {
    if (!state.isHighGforce) {
      if (_sGForce > 1.3) {
        emit(
          state.copyWith(
            isHighGforce: true,
            gForce: _sGForce,
            xAccData: _sXAcc,
            yAccData: _sYAcc,
            zAccData: _sZAcc,
            tripRecord: state.tripRecord.updateHighGForce(),
          ),
        );
      }
    } else if (_sGForce < 1.1) {
      emit(
        state.copyWith(
          isHighGforce: false,
          gForce: _sGForce,
          xAccData: _sXAcc,
          yAccData: _sYAcc,
          zAccData: _sZAcc,
        ),
      );
    }
  }

  // Uses buffered sensor values — only emits on threshold crossing, not on every reading
  void checkTurning() {
    if (!state.isTurning) {
      if (_sYGyro.abs() > 0.25) {
        emit(
          state.copyWith(
            isTurning: true,
            xGyroData: _sXGyro,
            yGyroData: _sYGyro,
            zGyroData: _sZGyro,
            tripRecord: state.tripRecord.updateTurning(_sYGyro > 0),
          ),
        );
      }
    } else if (_sYGyro.abs() < 0.1) {
      emit(
        state.copyWith(
          isTurning: false,
          xGyroData: _sXGyro,
          yGyroData: _sYGyro,
          zGyroData: _sZGyro,
        ),
      );
    }
  }

  Future<void> _listenForSensors() async {
    final gyroStream = gyroscopeEventStream(
      samplingPeriod: SensorInterval.normalInterval,
    );
    final accStream = userAccelerometerEventStream(
      samplingPeriod: SensorInterval.normalInterval,
    );

    try {
      _accSubscription = accStream.listen(
        (event) {
          _sXAcc = SensorsHelper.filterValue(_sXAcc, event.x);
          _sYAcc = SensorsHelper.filterValue(_sYAcc, event.y);
          _sZAcc = SensorsHelper.filterValue(_sZAcc, event.z);
          _sGForce = SensorsHelper.gForceCalc(
            SensorsHelper.accelerationSum(_sXAcc, _sYAcc, _sZAcc),
          );
          // Only emit on g-force threshold crossing — NOT on every reading
          checkGforce();
        },
        onError: (Object error, StackTrace stackTrace) async {
          _insertError('User accelerometer unavailable: $error');
          _sXAcc = 0;
          _sYAcc = 0;
          _sZAcc = 0;
          _sGForce = 0;
          emit(
            state.copyWith(
              xAccData: 0,
              yAccData: 0,
              zAccData: 0,
              gForce: 0,
              isHighGforce: false,
            ),
          );
          await _accSubscription?.cancel();
          _accSubscription = null;
        },
        cancelOnError: true,
      );
    } on PlatformException catch (e) {
      _insertError('User accelerometer unavailable: ${e.message ?? e.code}');
      emit(
        state.copyWith(
          xAccData: 0,
          yAccData: 0,
          zAccData: 0,
          gForce: 0,
          isHighGforce: false,
        ),
      );
    } catch (e) {
      _insertError('User accelerometer unavailable: $e');
      emit(
        state.copyWith(
          xAccData: 0,
          yAccData: 0,
          zAccData: 0,
          gForce: 0,
          isHighGforce: false,
        ),
      );
    }

    try {
      _gyroSubsription = gyroStream.listen(
        (event) {
          _sXGyro = event.x;
          _sYGyro = event.y;
          _sZGyro = event.z;
          // Only emit on turning threshold crossing
          checkTurning();
        },
        onError: (Object error, StackTrace stackTrace) async {
          _insertError('Gyroscope unavailable: $error');
          _sXGyro = 0;
          _sYGyro = 0;
          _sZGyro = 0;
          emit(
            state.copyWith(
              xGyroData: 0,
              yGyroData: 0,
              zGyroData: 0,
              isTurning: false,
            ),
          );
          await _gyroSubsription?.cancel();
          _gyroSubsription = null;
        },
        cancelOnError: true,
      );
    } on PlatformException catch (e) {
      _insertError('Gyroscope unavailable: ${e.message ?? e.code}');
      emit(
        state.copyWith(
          xGyroData: 0,
          yGyroData: 0,
          zGyroData: 0,
          isTurning: false,
        ),
      );
    } catch (e) {
      _insertError('Gyroscope unavailable: $e');
      emit(
        state.copyWith(
          xGyroData: 0,
          yGyroData: 0,
          zGyroData: 0,
          isTurning: false,
        ),
      );
    }

    // sensors_plus does not provide ambient temperature.
    emit(state.copyWith(isTemperatureAvaliable: false));

    // Barometer is optional on many devices; treat errors as "not available".
    try {
      _barometerSubscription =
          barometerEventStream(
            samplingPeriod: SensorInterval.normalInterval,
          ).listen(
            // Store to buffer only — flushed to state in secondTimer
            (event) {
              _sBarometer = event.pressure;
            },
            onError: (Object error, StackTrace stackTrace) async {
              BluetoothDebugLogger.instance.info(
                'Barometer unavailable (optional): $error',
                source: 'SENSOR',
              );
              emit(state.copyWith(isBarometerAvaliable: false, barometer: 0.0));
              await _barometerSubscription?.cancel();
              _barometerSubscription = null;
            },
            cancelOnError: true,
          );
      emit(state.copyWith(isBarometerAvaliable: true));
    } on PlatformException catch (e) {
      BluetoothDebugLogger.instance.info(
        'Barometer unavailable (optional): ${e.message ?? e.code}',
        source: 'SENSOR',
      );
      emit(state.copyWith(isBarometerAvaliable: false, barometer: 0.0));
    } catch (e) {
      BluetoothDebugLogger.instance.info(
        'Barometer unavailable (optional): $e',
        source: 'SENSOR',
      );
      emit(state.copyWith(isBarometerAvaliable: false, barometer: 0.0));
    }
  }

  void _onLocationChanged(LocationData currLocation) {
    final lastLocation = state.lastLocation;
    if (state.firstLocation == null) {
      emit(
        state.copyWith(
          firstLocation: currLocation,
          lastLocation: currLocation,
          gpsPoints: [currLocation.toLatLng],
        ),
      );
      return;
    }
    if (lastLocation == null) {
      emit(state.copyWith(lastLocation: currLocation));
      return;
    }
    final distance = LocationHelper.calculateDistance(
      lastLocation,
      currLocation,
    );
    if (distance < 100) return;
    final gpsPoints = List<LatLng>.from(state.gpsPoints);
    gpsPoints.add(currLocation.toLatLng);
    final angle = LocationHelper.calculateAngle(
      lastLocation,
      currLocation,
      distance,
    );
    double altitudeCumulation = LocationHelper.calculateAltitudeDiff(
      lastLocation,
      currLocation,
    );

    final totalDistance = state.tripRecord.gpsDistance + (distance / 1000);
    final altitudeCumulative =
        state.tripRecord.altitudeCumulative + altitudeCumulation;

    // Log GPS data
    DataLogger.instance.logMap({
      'latitude': currLocation.latitude,
      'longitude': currLocation.longitude,
      'altitude': currLocation.altitude,
      'speed': currLocation.speed,
      'heading': currLocation.heading,
      'distance': distance,
      'totalDistance': totalDistance,
      'slope': angle,
    }, prefix: 'GPS');

    emit(
      state.copyWith(
        lastLocation: currLocation,
        locationSlope: angle,
        locationHeight: currLocation.altitude ?? 0,
        direction: currLocation.heading ?? 0,
        gpsPoints: gpsPoints,
        tripRecord: state.tripRecord.copyWith(
          gpsSpeed: (currLocation.speed ?? 0) * 3600 / 1000,
          gpsDistance: totalDistance,
          altitudeCumulative: altitudeCumulative,
        ),
      ),
    );
  }

  /// Initialize cubit
  Future<void> init() async {
    emit(
      state.copyWith(
        isConnecting: true,
        isConnectingError: false,
        connectionError: null,
      ),
    );
    BluetoothDebugLogger.instance.info(
      'Rozpoczynanie sesji OBD (tryb ${state.isLocalMode ? 'lokalny' : 'Bluetooth'})',
      source: 'APP',
    );

    // Start data logging session
    await DataLogger.instance.startSession(
      metadata: {
        'deviceAddress': address,
        'vin': state.vin,
        'startTime': DateTime.now().toIso8601String(),
      },
    );

    // Start trip recording for JSON export
    TripStorage.instance.startRecording(
      metadata: {'deviceAddress': address, 'vin': state.vin},
    );

    if (address != null) {
      final bt = BTConnection();
      if (bt.isConnected && _matchesAddress(bt.connectedAddress, address)) {
        // The connection was established by connectSelectedDevice() — only
        // attach the live-session data handler and finish the setup here.
        bt.setDataHandler(_onDataReceived);
        _onSuccessfulConnection();
      } else {
        final connected = await bt.connect(
          address: address,
          onData: _onDataReceived,
          onSuccess: _onSuccessfulConnection,
          onError: _onConnectionError,
        );
        if (!connected && !state.isConnectingError && !isClosed) {
          _onConnectionError();
        }
      }
    } else {
      if (_everySecondTimer?.isActive != true) {
        _runTest();
      }
    }

    _listenForSensors();

    final gpsEnabled = await LocationHelper.checkLocationService();

    if (gpsEnabled) {
      Location.instance.changeSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 20,
      );
      locationSub = Location.instance.onLocationChanged.listen(
        _onLocationChanged,
      );
    }
  }

  /// Send command for preparing obd. Resolves false on the first failed send
  /// so initialization never continues over a dead socket.
  Future<bool> _sendInitializeCommands() async {
    for (final comm in initializeCommands) {
      final sent = await BTConnection().sendCommand(
        comm,
        onError: _insertError,
      );
      if (!sent) return false;
      if (comm == 'AT Z') {
        await Future.delayed(const Duration(milliseconds: 1000));
      } else {
        await Future.delayed(const Duration(milliseconds: 200));
      }
    }
    return true;
  }

  Future<void> initializeObd() async {
    emit(
      LiveDataState.init(
        pids: state.supportedPids,
        localFile: state.localData,
        fuelPrice: state.fuelPrice,
        tankSize: state.tripRecord.tankSize,
      ).copyWith(isObdConnected: state.isObdConnected, isConnecting: true),
    );
    if (!await _sendInitializeCommands()) {
      _onConnectionError();
      return;
    }
    commands.add(BatteryVoltageCommand());
    commands.add(VinCommand());
    emit(
      state.copyWith(
        isRunning: true,
        isConnecting: false,
        isObdConnected: true,
        isConnectingError: false,
        connectionError: null,
      ),
    );
    _startSecondTimer();
    _startScoreTimer();

    lastReciveCommandTime = DateTime.now();
    _decideNextMove();
  }

  void sendCheckPidsCommands() {
    specialCommands.addAll(checkPidsCommands);
  }

  /// Start timer, which fire every second
  void _startSecondTimer() {
    _everySecondTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final now = DateTime.now();
      final isMotorOff =
          commands.safeFirst<FuelSystemStatusCommand>()?.status ==
          FuelSystemStatus.motorOff;
      final noData =
          now.difference(lastReciveCommandTime).inSeconds >=
          AppDurations.maxNoDataReciveSeconds;
      if ((noData || isMotorOff) && state.isRunning && !state.isTripClosing) {
        if (!state.isLocalMode) {
          try {
            if (isMotorOff) {
              AlertCenter.show(Alerts.tripEndedEngineOff());
            } else {
              AlertCenter.show(Alerts.tripEndedNoData());
            }
          } catch (_) {}
        }
        // If no data received, perform immediate disconnect and close UI.
        motorOff(immediate: noData);
      }
      final speed = commands.safeFirst<SpeedCommand>()?.result ?? 0;
      final rpm = commands.safeFirst<RpmCommand>()?.result ?? 0;
      final fuelStatus = commands.safeFirst<FuelSystemStatusCommand>();
      final tripStatus = fuelStatus?.tripStatus(speed);

      // Idle OBD throttle tracking
      if (speed > 0) {
        _idleSeconds = 0;
      } else {
        _idleSeconds++;
      }

      // --- Driving alerts ---
      if (state.isRunning && !state.isTripClosing && !state.isLocalMode) {
        _checkDrivingAlerts(now, rpm.toDouble());
      }

      // Log periodic state snapshot (sensors, calculated values)
      final snapshotData = {
        'speed': speed,
        'rpm': rpm,
        'gForce': state.gForce,
        'xAcc': state.xAccData,
        'yAcc': state.yAccData,
        'zAcc': state.zAccData,
        'tripStatus': tripStatus?.name,
        'usedFuel': state.tripRecord.usedFuel,
        'distance': state.tripRecord.distance,
        'avgFuelConsumption': state.tripRecord.avgFuelConsumption,
        'instFuelConsumption': state.tripRecord.instFuelConsumption,
        'fuelLevel': state.tripRecord.currentFuelLvl,
        'gpsSpeed': state.tripRecord.gpsSpeed,
        'altitude': state.locationHeight,
        'slope': state.locationSlope,
      };
      DataLogger.instance.logMap(snapshotData, prefix: 'SNAPSHOT');

      // Record snapshot for trip JSON export
      TripStorage.instance.recordSnapshot(snapshotData);

      // Jerk detection: sudden G-force change > 0.3 g between 1-second samples
      final jerkDetected =
          state.isRunning &&
          _sGForce > 0.15 &&
          (_sGForce - _prevGForce).abs() > 0.3;
      _prevGForce = _sGForce;

      // Build updated record: status + speed variance/band + conditional jerk
      var updatedRecord = state.tripRecord
          .updateTripStatus(speed, rpm, tripStatus)
          .updateSpeedSample(speed.toInt());
      if (jerkDetected && state.tripRecord.tripStatus.isDriving) {
        updatedRecord = updatedRecord.registerJerkEvent();
      }

      emit(
        state.copyWith(
          averageResponseTime: averageResponseTime,
          totalResponseTime: totalResponseTime,
          tripRecord: updatedRecord,
          // Flush buffered sensor values once per second
          xAccData: _sXAcc,
          yAccData: _sYAcc,
          zAccData: _sZAcc,
          gForce: _sGForce,
          xGyroData: _sXGyro,
          yGyroData: _sYGyro,
          zGyroData: _sZGyro,
          barometer: _sBarometer,
        ),
      );

      // Push live data to Android Auto
      AndroidAutoService.updateCarData(
        speed: speed.toInt(),
        rpm: rpm.toInt(),
        coolantTemp: commands.engineCoolantTemp?.toInt(),
        fuelLevel: state.tripRecord.currentFuelLvl >= 0
            ? state.tripRecord.currentFuelLvl
            : null,
        engineLoad: commands.safeFirst<EngineLoadCommand>()?.result.toDouble(),
        instFuel: state.tripRecord.instFuelConsumption > 0
            ? state.tripRecord.instFuelConsumption
            : null,
        avgFuel: state.tripRecord.avgFuelConsumption > 0
            ? state.tripRecord.avgFuelConsumption
            : null,
        voltage: commands.safeFirst<BatteryVoltageCommand>()?.result.toDouble(),
        tripDistance: state.tripRecord.distance,
        isConnected: state.isRunning && !state.isTripClosing,
      );
    });
  }

  /// Check driving-condition alerts with per-category cooldown debounce.
  void _checkDrivingAlerts(DateTime now, double rpm) {
    bool _canAlert(DateTime? last) =>
        last == null || now.difference(last) >= _alertCooldown;

    // 1. Low alternator voltage
    final voltage = commands
        .safeFirst<BatteryVoltageCommand>()
        ?.result
        .toDouble();
    if (voltage != null &&
        voltage > 0 &&
        voltage < Constants.minModuleVoltage &&
        _canAlert(_lastVoltageAlertTime)) {
      _lastVoltageAlertTime = now;
      AlertCenter.show(Alerts.lowVoltage(voltage));
    }

    // 2. Coolant overheating (>110 °C)
    final coolant = commands.engineCoolantTemp;
    if (coolant != null && coolant > 110 && _canAlert(_lastCoolantAlertTime)) {
      _lastCoolantAlertTime = now;
      AlertCenter.show(Alerts.coolantOverheat(coolant));
    }

    // 3. Prolonged high RPM driving
    if (rpm > Constants.upperRPMLimit) {
      _highRpmSeconds++;
    } else {
      _highRpmSeconds = 0;
    }
    if (_highRpmSeconds >= _highRpmAlertThresholdSeconds &&
        _canAlert(_lastHighRpmAlertTime)) {
      _lastHighRpmAlertTime = now;
      AlertCenter.show(Alerts.highRpmTooLong(_highRpmSeconds));
    }
  }

  void _startScoreTimer() {
    _everyMinuteTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      calculateScore();
    });
  }

  /// Testing local file of recorded trips
  Future<void> _runTest() async {
    final json = await rootBundle.loadString(
      'assets/json/${state.localData}.json',
    );
    final decoded = List<Map<String, dynamic>>.from(jsonDecode(json));
    final testCommands = decoded.map(TestCommand.fromJson).toList();
    emit(state.localMode());
    commands.add(BatteryVoltageCommand());
    commands.add(VinCommand());
    _startSecondTimer();
    _startScoreTimer();
    int index = 0;
    final percentyl = testCommands.length > 10000
        ? testCommands.length ~/ 10000
        : 1; // 0.01%
    for (final testCommand in testCommands) {
      if (!state.isLocalMode) break;
      commands
          .safeFirstWhere(
            (element) =>
                element.command == testCommand.command.replaceAll(' ', ''),
          )
          ?.sendCommand(isLocalMode: true);
      if (testCommand.responseTime > 0) {
        await Future.delayed(Duration(milliseconds: testCommand.responseTime));
      } else {
        await Future.delayed(const Duration(milliseconds: 10));
      }
      if (_everySecondTimer?.isActive == true) {
        _onDataReceived(testCommand.data);
        index++;
        if (index % percentyl == 0) {
          final percentage = (index / testCommands.length) * 100;
          emit(state.copyWith(localTripProgress: percentage));
        }
      }
    }

    _everySecondTimer?.cancel();
    _everyMinuteTimer?.cancel();
    if (!isClosed) {
      emit(state.copyWith(localTripProgress: 100));
    }
  }

  /// Replay a saved trip file as if it were live OBD data.
  Future<void> replayFromPath(String path, Settings settings) async {
    if (state.isRunning) return;
    _everyMinuteTimer?.cancel();
    _everySecondTimer?.cancel();
    reset();
    final savedTrip = await TripStorage.instance.loadTrip(path);
    if (savedTrip == null || savedTrip.obdSnapshots.isEmpty) return;
    address = null;
    emit(
      LiveDataState.init(
        localFile: null,
        fuelPrice: settings.fuelPrice,
        tankSize: settings.tankSize,
      ),
    );
    emit(state.localMode());
    int prevElapsed = 0;
    for (final snapshot in savedTrip.obdSnapshots) {
      if (!state.isLocalMode) break;
      final delay = (snapshot.elapsedMs - prevElapsed).clamp(0, 2000);
      if (delay > 0) await Future.delayed(Duration(milliseconds: delay));
      prevElapsed = snapshot.elapsedMs;
      replayRpm = (snapshot.data['rpm'] as num?)?.toDouble();

      final prevRecord = state.tripRecord;
      final fuelLvl = (snapshot.data['fuelLevel'] as num?)?.toDouble() ?? -1;
      final startFuel = prevRecord.startFuelLvl >= 0
          ? prevRecord.startFuelLvl
          : fuelLvl;

      emit(
        state.copyWith(
          tripRecord: prevRecord.copyWith(
            startFuelLvl: startFuel,
            currentFuelLvl: fuelLvl,
            currentSpeed: (snapshot.data['speed'] as num?)?.toInt() ?? -1,
            gpsSpeed: (snapshot.data['gpsSpeed'] as num?)?.toDouble() ?? -1,
            distance:
                (snapshot.data['distance'] as num?)?.toDouble() ??
                prevRecord.distance,
            usedFuel:
                (snapshot.data['usedFuel'] as num?)?.toDouble() ??
                prevRecord.usedFuel,
            instFuelConsumption:
                (snapshot.data['instFuelConsumption'] as num?)?.toDouble() ??
                -1,
            tripSeconds: snapshot.elapsedMs ~/ 1000,
          ),
        ),
      );
    }
    replayRpm = null;
  }

  /// Modify commands list
  void editCommandList(bool value, String pid) {
    if (value) {
      addCommand(pid);
    } else {
      removeCommand(pid);
    }
  }

  void addCommand(String command) {
    final pid = PIDExtension.code(command.substring(command.length - 2));
    final obdCommand = pid.command;
    if (obdCommand == null) {
      Logger.logToFile('Unsupported PID: $command');
      return;
    }

    commands.add(obdCommand);
  }

  void removeCommand(String command) {
    commands.removeWhere((element) => element.command == command);
  }

  /// Find next command to send
  Future<void> _sendNextCommand() async {
    // Throttle OBD polling when idling >30 s — reduces BT traffic & CPU wake-ups
    if (_idleSeconds > 30) {
      await Future.delayed(const Duration(milliseconds: 300));
    }
    String? _command;
    if (pidsQueue.isNotEmpty) {
      _command = pidsQueue.removeFirst();
    } else if (specialCommands.isNotEmpty) {
      _command = specialCommands.removeFirst();
    } else {
      // On every other cycle inject a priority speed/RPM poll so they are
      // queried ~2× as often as the rest of the PID list.
      _pollCycleCounter++;
      if (_pollCycleCounter % 2 == 1) {
        // Alternate between speed and RPM on odd cycles.
        final isSpeedCycle = (_pollCycleCounter ~/ 2) % 2 == 0;
        final priorityCmd = isSpeedCycle
            ? commands.safeFirst<SpeedCommand>()
            : commands.safeFirst<RpmCommand>();
        if (priorityCmd != null) {
          _command = priorityCmd.command; // bypass waitTimes
        }
      }
      // Fall through to normal round-robin if no priority command produced.
      if (_command == null) {
        while (_command == null) {
          if (commands.isNotEmpty) {
            _commandIndex++;
            _commandIndex %= commands.length;
            _command = commands[_commandIndex].sendCommand();
          }
        }
      }
    }
    await BTConnection().sendCommand(
      _command,
      onError: (error) {
        final decision = CommandSendErrorPolicy.decide(error);

        switch (decision.action) {
          case CommandSendErrorAction.triggerConnectionError:
            _onConnectionError();
          case CommandSendErrorAction.logCommandError:
            _insertError(error);
        }
      },
    );
  }

  /// Process closing trip after detect motor off
  Future<void> motorOff({bool immediate = false}) async {
    if (state.isLocalMode) return;
    _everySecondTimer?.cancel();

    // Stop data logging session
    await DataLogger.instance.stopSession();

    // Save trip to JSON file
    if (state.tripRecord.totalTripSeconds > 30) {
      await TripStorage.instance.stopRecording(
        _tripRecordToJson(state.tripRecord),
        metadata: {'vin': state.vin, 'deviceAddress': address},
      );
    } else {
      TripStorage.instance.cancelRecording();
    }

    final fuelLevel = commands.fuelLevel;
    if (fuelLevel != null) {
      GlobalBlocs.settings.updateLeftFuel(fuelLevel);
      GlobalBlocs.settings.updateStats(
        fuelLeft: fuelLevel,
        distance: state.tripRecord.distance,
        fuelUsed: state.tripRecord.totalFuelUsed,
      );
    }

    emit(state.copyWith(isTripClosing: true, isTripEnded: true));

    // Ensure BT is closed and data subscriptions cancelled
    await BTConnection().close();

    if (state.tripRecord.totalTripSeconds > 30) {
      await LocalDataStore.saveTripDataset(state.datasets);
      await generateTripSummary();
    }

    address = null; // Allow auto-reconnect after trip ends

    if (immediate) {
      // Immediately go back / close live-data UI
      if (Navigation.instance.canPop()) Navigation.instance.pop();
    } else {
      await goBackWithDelay();
    }

    // Reset active-trip flags so the home screen shows "Nie połączono"
    emit(
      state.copyWith(
        isTripClosing: false,
        isRunning: false,
        isObdConnected: false,
        connectionError: null,
      ),
    );
  }

  /// Wait x seconds before closing with showing info to user
  Future<void> goBackWithDelay() async {
    await Future.delayed(AppDurations.closingTripDuration);
    if (Navigation.instance.canPop()) Navigation.instance.pop();
  }

  Future<void> calculateScore() async {
    final tripScoreModel = state.toTripScoreModel();
    if (!state.isLocalMode) {
      final tripDataset = TripDatasetModelExtension.fromTripScoreModel(
        tripScoreModel,
      );
      emit(state.addDataset(tripDataset));
    }
    final data = TripDatasetModelExtension.fromTripScoreModel(tripScoreModel);
    final eco = ecoModel?.predict(
      DataFrame([data.toEcoRow], headerExists: false),
    );
    final smooth = smoothModel?.predict(
      DataFrame([data.toSmoothRow], headerExists: false),
    );
    final ecoScore = eco?.rows.first.first as double;
    final smoothScore = smooth?.rows.first.first as double;
    final drivingStyleScore = DrivingStyleScorer.computeLive(tripScoreModel);
    emit(
      state.copyWith(
        ecoScore: ecoScore,
        smoothScore: smoothScore,
        previousEcoScore: state.ecoScore,
        previousSmoothScore: state.smoothScore,
        drivingStyleScore: drivingStyleScore,
      ),
    );
    lastTripScoreModel = tripScoreModel;
  }

  TripScoreModel? lastTripScoreModel;

  Future<void> generateTripSummary() async {
    final tripScoreModel = state.toTripScoreModel();

    // Classify route type and compute driving style score
    final routeType = RouteClassifier.classify(
      urbanSeconds: tripScoreModel.urbanSeconds,
      suburbanSeconds: tripScoreModel.suburbanSeconds,
      highwaySeconds: tripScoreModel.highwaySeconds,
    );
    final score = DrivingStyleScorer.compute(tripScoreModel, routeType);
    final insights = InsightEngine.analyze(tripScoreModel, routeType);

    // Efficiency delta vs personal average for same route type
    double? efficiencyDelta;
    final profile = GlobalBlocs.driverProfile.state.profile;
    if (profile != null && tripScoreModel.avgFuelConsumption > 0) {
      final baseline = routeType == RouteType.highway
          ? profile.highwayBaseline
          : routeType == RouteType.urban
          ? profile.urbanBaseline
          : profile.overallBaseline;
      if (baseline != null && baseline.hasEnoughData && baseline.fuelMean > 0) {
        efficiencyDelta =
            ((baseline.fuelMean - tripScoreModel.avgFuelConsumption) /
                    baseline.fuelMean *
                    100)
                .clamp(-50.0, 50.0);
      }
    }

    final analysis = TripAnalysis(
      score: score,
      routeType: routeType.name,
      efficiencyDelta: efficiencyDelta,
      insights: insights,
    );

    final tripSummary = TripSummary(
      id: const Uuid().v1(),
      startTripTime: state.tripRecord.startTripDate,
      endTripTime: DateTime.now(),
      distance: state.tripRecord.distance,
      gpsDistance: state.tripRecord.gpsDistance,
      avgSpeed: state.tripRecord.averageSpeed,
      fuelUsed: state.tripRecord.usedFuel,
      tripSeconds: state.tripRecord.tripSeconds,
      idleTripSeconds: state.tripRecord.idleTripSeconds,
      rapidAccelerations: state.tripRecord.rapidAccelerations,
      rapidBreakings: state.tripRecord.rapidBreakings,
      startFuelLvl: state.tripRecord.startFuelLvl,
      endFuelLvl: state.tripRecord.currentFuelLvl,
      fuelPrice: state.fuelPrice,
      avgFuelConsumption: state.tripRecord.avgFuelConsumption,
      savedFuel: state.tripRecord.savedFuel,
      idleFuel: state.tripRecord.idleUsedFuel,
      driveFuel: state.tripRecord.usedFuel,
      startLocation: state.firstLocation?.toLatLng,
      endLocation: state.lastLocation?.toLatLng,
      hightGforce: state.tripRecord.highGforce,
      leftTurns: state.tripRecord.leftTurns,
      rightTurns: state.tripRecord.rightTurns,
      tankSize: state.tripRecord.tankSize,
      altitudeCumulative: state.tripRecord.altitudeCumulative,
      overRPMDriveTime: state.tripRecord.overRPMDriveTime,
      underRPMDriveTime: state.tripRecord.underRPMDriveTime,
      locations: state.gpsPoints,
      accDecc: state.tripRecord.accDecc,
      starts: state.tripRecord.starts,
      ecoScore: state.ecoScore,
      smoothScore: state.smoothScore,
      vin: GlobalBlocs.settings.state.settings.vin,
      analysis: analysis,
    );
    await LocalDataStore.saveTripSummary(tripSummary);

    // Recompute and persist updated driver profile
    await GlobalBlocs.driverProfile.computeAndSave();
  }

  /// Save commands for future local testing
  Future<void> saveCommands() async {
    try {
      await TripFiles.saveCommandsToFile(testCommands);
      testCommands.clear();
    } catch (e) {
      _insertError(e.toString());
    }
  }

  /// Check if need to send special command
  void _decideNextMove() {
    final specialCommand = state.pidsChecker.nextReadPidsPart;
    if (specialCommand != null && specialCommands.isEmpty) {
      specialCommands.add(specialCommand);
    }
    _sendNextCommand();
  }

  /// Processing fetched data from OBD II
  void _onDataReceived(Uint8List data) {
    if (isClosed) return;
    try {
      String dataString = String.fromCharCodes(data);
      emit(state.copyWith(lastReceivedData: dataString));
      if (dataString.trim().isEmpty) {
        return;
      }

      /// Fetching battery voltage
      if (dataString.contains('.') && dataString.contains('V')) {
        _processBatteryVoltageCommand(dataString, data);
      }

      if (dataString.endsWith(Strings.promptCharacter)) {
        mode22Scanner?.onPrompt();
        if (!state.isLocalMode && state.isRunning) {
          _decideNextMove();
        }

        return;
      }
      lastReciveCommandTime = DateTime.now();

      /// Fetch vin data
      if (dataString.startsWith('014')) {
        final receivedData = ReceivedData(
          data: data,
          command: '0902',
          splitted: [dataString],
        );
        final now = DateTime.now();
        final difference = now
            .difference(lastTestCommandTime)
            .inMilliseconds
            .abs();
        lastTestCommandTime = now;

        // Create test commands
        if (!state.isLocalMode) {
          final testCommand = TestCommand(
            '09${receivedData.command}',
            difference,
            data,
          );
          testCommands.add(testCommand);
        }
        commands.safeFirst<VinCommand>()?.commandBack(
          receivedData.data,
          state.isLocalMode,
        );

        final vin = commands.safeFirst<VinCommand>()?.vin;
        emit(state.copyWith(vin: vin));
        GlobalBlocs.settings.updateVin(vin);
        return;
      } else if (dataString.startsWith('62')) {
        mode22Scanner?.onResponse(dataString);
        _processMode22Response(dataString, data);
        return;
      } else if (dataString.startsWith('41')) {
        final receivedData = _convertReceivedData(dataString);
        final pid = PIDExtension.code(receivedData.command);
        final specialPid = SpecialPIDExtension.code(receivedData.command);
        final now = DateTime.now();
        final difference = now
            .difference(lastTestCommandTime)
            .inMilliseconds
            .abs();
        lastTestCommandTime = now;

        // Create test commands
        if (!state.isLocalMode) {
          final testCommand = TestCommand(
            '01${receivedData.command}',
            difference,
            data,
          );
          testCommands.add(testCommand);
        }

        if (pid != PID.unknown && commands.isNotEmpty) {
          final dataIndex = commands.lastIndexWhere(
            (element) => element.command.substring(2) == receivedData.command,
          );
          if (dataIndex == -1) return;
          commands[dataIndex].commandBack(receivedData.data, state.isLocalMode);

          final tripRecord = state.tripRecord;
          final command = commands[dataIndex];

          // Log command to DataLogger
          DataLogger.instance.logCommand(command);

          switch (pid) {
            case PID.fuelSystemStatus:
              if (command is FuelSystemStatusCommand) {
                emit(state.copyWith(fuelSystemStatus: command.status));
              }
              break;
            case PID.fuelLevel:
              if (command is FuelLevelCommand) {
                final current = command.result.toDouble();
                final cached = GlobalBlocs.settings.state.settings.leftFuel;
                if (cached != null &&
                    current > cached + Constants.minFuelDiff &&
                    !state.alreadyAskedForFueling) {
                  AlertCenter.show(Alerts.refuelRecognized(current - cached));
                  emit(state.copyWith(alreadyAskedForFueling: true));
                }
                emit(
                  state.copyWith(tripRecord: tripRecord.updateFuelLvl(current)),
                );
              }
              break;
            case PID.maf:
              if (command is MafCommand) {
                final shortFuelTrim = _calculateShortFuelTrim();
                final longFuelTrim = _calculateLongFuelTrim();
                final instFuelConsumption = command.fuel100km(
                  tripRecord.currentSpeed,
                  shortFuelTrim,
                  longFuelTrim,
                  commands.airFuelRatio ?? 1.0,
                );

                emit(
                  state.copyWith(
                    fuelConsumptionSource: FuelConsumptionSource.maf,
                    tripRecord: tripRecord
                        .updateUsedFuel(
                          command.fuelUsed(),
                          commands.speed,
                          commands.fuelSystemStatus,
                          state.fuelPrice,
                        )
                        .copyWith(instFuelConsumption: instFuelConsumption),
                  ),
                );
              }
              break;
            case PID.intakeManifoldAbsolutePressure:
              if (command is MapCommand) {
                // Oblicz zużycie paliwa z MAP gdy MAF nie jest dostępny
                // Sprawdzamy czy MAF (PID 10) jest na liście obsługiwanych PIDów
                final mafPid = '01${Pids.maf}'; // 0110
                final hasMaf =
                    state.supportedPids.contains(mafPid) ||
                    state.supportedPids.contains(Pids.maf);
                if (!hasMaf) {
                  final shortFuelTrim = _calculateShortFuelTrim();
                  final longFuelTrim = _calculateLongFuelTrim();
                  final settingsCapacity =
                      GlobalBlocs.settings.state.settings.engineCapacity;
                  // Domyślnie 1600 cm³ jeśli nie podano lub 0
                  final engineCapacity = settingsCapacity > 0
                      ? settingsCapacity
                      : 1600;
                  final rpm = commands.rpm;
                  final intakeAirTemp = commands.intakeAirTemp;

                  final instFuelConsumption = command.fuel100kmFromMAP(
                    speed: tripRecord.currentSpeed,
                    rpm: rpm,
                    intakeAirTemp: intakeAirTemp,
                    engineDisplacementCc: engineCapacity,
                    longTerm: longFuelTrim,
                    shortTerm: shortFuelTrim,
                    ratio: commands.airFuelRatio ?? 1.0,
                  );

                  emit(
                    state.copyWith(
                      fuelConsumptionSource: FuelConsumptionSource.map,
                      tripRecord: tripRecord
                          .updateUsedFuel(
                            command.fuelUsed(),
                            commands.speed,
                            commands.fuelSystemStatus,
                            state.fuelPrice,
                          )
                          .copyWith(instFuelConsumption: instFuelConsumption),
                    ),
                  );
                }
              }
              break;
            case PID.engineFuelRate:
              if (command is EngineFuelRateCommand) {
                // Tertiary fuel source: use when neither MAF nor MAP are active
                final hasMafActive = commands.any((c) => c is MafCommand);
                final hasMapActive = commands.any((c) => c is MapCommand);
                if (!hasMafActive && !hasMapActive) {
                  final rateL_h = command.result.toDouble();
                  final deltaSeconds = command.differenceMiliseconds / 1000.0;
                  final fuelUsed = rateL_h * deltaSeconds / 3600.0;
                  final speed = tripRecord.currentSpeed;
                  // Instantaneous consumption in L/100km; fallback to L/h when idle
                  final instFuelConsumption = speed > 0
                      ? (rateL_h / speed) * 100.0
                      : rateL_h;
                  emit(
                    state.copyWith(
                      fuelConsumptionSource: FuelConsumptionSource.fuelRate,
                      tripRecord: tripRecord
                          .updateUsedFuel(
                            fuelUsed,
                            commands.speed,
                            commands.fuelSystemStatus,
                            state.fuelPrice,
                          )
                          .copyWith(instFuelConsumption: instFuelConsumption),
                    ),
                  );
                }
              }
              break;
            case PID.speed:
              if (command is SpeedCommand) {
                final acceleration = command.acceleration();
                final accelerations = List<double>.from(state.acceleration);
                accelerations.addWithMax(acceleration, 100);
                emit(
                  state.copyWith(
                    acceleration: accelerations,
                    tripRecord: tripRecord
                        .updateDistance(
                          command.distanceTraveled,
                          command.result.toInt(),
                        )
                        .updateRapidAcceleration(acceleration: acceleration),
                  ),
                );
              }
              break;
            default:
              break;
          }
        } else if (specialPid != SpecialPID.unknown) {
          _processSpecialPid(receivedData);
        } else {
          final error = commands.isEmpty
              ? 'Commands list is empty'
              : 'Unsupported pid: ${receivedData.command}, description: ${pidsDescription[receivedData.command]}';
          _insertError(error);
        }
      } else if (dataString.startsWith('7F22') ||
          dataString.toUpperCase().contains('NO DATA')) {
        // Negative / no-data response — may belong to a Mode 22 scan probe.
        mode22Scanner?.onResponse(dataString);
      } else {
        _insertError('Not recognized data: $dataString, values: $data');
      }
    } catch (e) {
      _insertError(e.toString());
    }
  }

  void _processBatteryVoltageCommand(String dataString, Uint8List data) {
    final dataIndex = commands.lastIndexWhere(
      (element) => element is BatteryVoltageCommand,
    );
    var numbers = doubleRE
        .allMatches(dataString)
        .map((m) => double.tryParse(m[0] ?? ''))
        .toList();
    final value = numbers.first;

    if (dataIndex == -1 || value == null) return;
    final voltage = (value * 10).toInt();
    commands[dataIndex].commandBack([voltage], state.isLocalMode);

    final now = DateTime.now();
    final difference = now.difference(lastTestCommandTime).inMilliseconds.abs();
    lastTestCommandTime = now;

    // Create test commands
    if (!state.isLocalMode) {
      final testCommand = TestCommand('ATRV', difference, data);
      testCommands.add(testCommand);
    }
  }

  void _processSpecialPid(ReceivedData receivedData) {
    final pids = CheckPidsCommand.extractSupportedPids(
      receivedData.splitted,
      receivedData.command,
    );
    final checkPid = pids
        .where((element) => checkPidsCommands.contains(element))
        .toList();
    if (checkPid.isNotEmpty) {
      final special = checkPid.first;
      specialCommands.add(special);
      pids.remove(special);
      emit(state.updateSupportedPidsPart(special));
    }
    final currentPids = List<String>.from(state.supportedPids);
    for (var pid in pids) {
      if (!currentPids.contains(pid)) addCommand(pid);
    }
    currentPids.addAll(pids);
    emit(
      state
          .updateReadedPidsPart('01${receivedData.command}')
          .copyWith(supportedPids: currentPids.toSet().toList()),
    );
  }

  /// Handle a Mode 22 response (prefix `62`).
  /// Wire format: `62 XX YY [data bytes]`
  ///   - bytes 1–2 = 4-char PID code (e.g. `F441`)
  ///   - bytes 3..n = payload
  void _processMode22Response(String dataString, Uint8List raw) {
    if (dataString.length < 6) return; // need at least 62 + 2-byte PID
    final pidCode = dataString.substring(2, 6).toUpperCase();
    final dataIndex = commands.lastIndexWhere(
      (c) => c is Mode22ObdCommand && c.mode22PidCode == pidCode,
    );
    if (dataIndex == -1) return;

    final splitted = <String>[];
    for (int i = 0; i <= dataString.length - 2; i += 2) {
      splitted.add(dataString.substring(i, i + 2));
    }
    // Skip service byte (62) and 2-byte PID echo (bytes 1+2) → data from index 3
    final payloadBytes = splitted
        .skip(3)
        .map((hex) => int.tryParse(hex, radix: 16) ?? 0)
        .toList();

    commands[dataIndex].commandBack(payloadBytes, state.isLocalMode);
  }

  // Convert [dataString] to more readable struct
  ReceivedData _convertReceivedData(String dataString) {
    final splitted = <String>[];
    for (int i = 0; i <= dataString.length - 2; i += 2) {
      splitted.add(dataString.substring(i, i + 2));
    }
    final data = splitted
        .skip(2)
        .map((hex) => int.parse(hex, radix: 16))
        .toList();

    return ReceivedData(data: data, command: splitted[1], splitted: splitted);
  }

  void _insertError(String error) {
    final errors = List<String>.from(state.errors);
    errors.add(error);
    Logger.logToFile(error);
    BluetoothDebugLogger.instance.error(error);
    emit(state.copyWith(errors: errors));
  }

  void listenAllPids(List<String> pids) {
    pidsQueue.addAll(pids);
  }

  int get totalResponseTime => commands.isEmpty
      ? 0
      : commands.fold<int>(
          0,
          (previousValue, element) => previousValue + element.responseTime,
        );

  int get averageResponseTime =>
      commands.isEmpty ? 0 : (totalResponseTime / commands.length).ceil();

  double _calculateShortFuelTrim() => (commands.stft1 + commands.stft2) / 100;
  double _calculateLongFuelTrim() => (commands.ltft1 + commands.ltft2) / 100;

  /// Convert TripRecord to JSON map for storage
  Map<String, dynamic> _tripRecordToJson(TripRecord record) => {
    'startFuelLvl': record.startFuelLvl,
    'currentFuelLvl': record.currentFuelLvl,
    'instFuelConsumption': record.instFuelConsumption,
    'usedFuel': record.usedFuel,
    'idleUsedFuel': record.idleUsedFuel,
    'savedFuel': record.savedFuel,
    'tankSize': record.tankSize,
    'fuelPrice': record.fuelPrice,
    'gpsSpeed': record.gpsSpeed,
    'gpsDistance': record.gpsDistance,
    'altitudeCumulative': record.altitudeCumulative,
    'startTripDate': record.startTripDate.toIso8601String(),
    'tripSeconds': record.tripSeconds,
    'idleTripSeconds': record.idleTripSeconds,
    'currentDriveInterval': record.currentDriveInterval,
    'overRPMDriveTime': record.overRPMDriveTime,
    'underRPMDriveTime': record.underRPMDriveTime,
    'distance': record.distance,
    'currentSpeed': record.currentSpeed,
    'tripStatus': record.tripStatus.name,
    'rapidAccelerations': record.rapidAccelerations,
    'rapidBreakings': record.rapidBreakings,
    'leftTurns': record.leftTurns,
    'rightTurns': record.rightTurns,
    'highGforce': record.highGforce,
    'starts': record.starts,
    'accDecc': record.accDecc,
    // Computed values
    'totalFuelUsed': record.totalFuelUsed,
    'avgFuelConsumption': record.avgFuelConsumption,
    'averageSpeed': record.averageSpeed,
  };

  @override
  Future<void> close() async {
    _everySecondTimer?.cancel();
    _everyMinuteTimer?.cancel();
    await _nativeObdSub?.cancel();
    // await saveCommands();

    // Stop data logging if still running
    if (DataLogger.instance.isLogging) {
      await DataLogger.instance.stopSession();
    }

    // Cancel trip recording if still running
    if (TripStorage.instance.isRecording) {
      TripStorage.instance.cancelRecording();
    }

    BTConnection().connectionState.removeListener(_onBluetoothStateChanged);
    await BTConnection().close();
    await locationSub?.cancel();
    await _accSubscription?.cancel();
    await _gyroSubsription?.cancel();
    await _barometerSubscription?.cancel();
    await _autoEventSub?.cancel();
    super.close();
  }
}
