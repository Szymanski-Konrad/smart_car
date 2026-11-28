import 'dart:async';
import 'dart:convert';

import 'package:bloc/bloc.dart';
import 'package:csv/csv.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_classic_serial/flutter_bluetooth_classic.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/repositories/storage.dart';
import 'package:smart_car_old/app/resources/constants.dart';
import 'package:smart_car_old/models/fuel_logs/fuel_log.dart';
import 'package:smart_car_old/models/gas_stations/gas_station.dart';
import 'package:smart_car_old/models/settings.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_deserializer.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_state.dart';
import 'package:smart_car_old/services/local_data_store.dart';
import 'package:smart_car_old/utils/logger.dart';
import 'package:smart_car_old/utils/obd_line_ending.dart';
import 'package:uuid/uuid.dart';

class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit() : super(SettingsStateExtension.initial);

  Timer? saveTimer;

  Future<void> loadSettings() async {
    final settings = SettingsDeserializer.parseSettings(
      await Storage.getSettingsJson(),
      localFiles: Constants.localFiles,
      onError: Logger.logToFile,
    );

    final stats = SettingsDeserializer.parseStatistics(
      await Storage.getStatisticsJson(),
      onError: Logger.logToFile,
    );

    ObdLineEndingSettings.current = settings.obdLineEnding;
    emit(state.copyWith(settings: settings, stats: stats));
  }

  void updateObdLineEnding(ObdLineEnding value) {
    ObdLineEndingSettings.current = value;
    emit(
      state.copyWith(settings: state.settings.copyWith(obdLineEnding: value)),
    );
    startTimer();
  }

  Future<void> saveSettings() async {
    final json = jsonEncode(state.settings);
    await Storage.updateSettings(json);
    changeSaved(true);
  }

  Future<void> saveStats() async {
    final json = jsonEncode(state.stats.toJson());
    await Storage.updateStatistics(json);
  }

  void changeSaved(bool value) {
    emit(state.copyWith(isSaved: value));
  }

  void updateDevice(BluetoothDevice device) {
    emit(
      state.copyWith(
        settings: state.settings.copyWith(
          deviceAddress: device.address,
          deviceName: device.name,
        ),
      ),
    );
    startTimer();
  }

  void updateJson(String? value) {
    if (value != null) {
      emit(
        state.copyWith(settings: state.settings.copyWith(selectedJson: value)),
      );
      startTimer();
    }
  }

  void updateEngineCapacity(String input) {
    final value = int.tryParse(input);
    if (value != null) {
      emit(
        state.copyWith(
          settings: state.settings.copyWith(engineCapacity: value),
        ),
      );
      startTimer();
    }
  }

  void updateFuelPrice(String input) {
    final value = double.tryParse(input);
    if (value != null) {
      emit(state.copyWith(settings: state.settings.copyWith(fuelPrice: value)));
      startTimer();
    }
  }

  void updateHorsepower(String input) {
    final value = int.tryParse(input);
    if (value != null) {
      emit(
        state.copyWith(settings: state.settings.copyWith(horsepower: value)),
      );
      startTimer();
    }
  }

  Future<void> convertCSV() async {
    final data = await rootBundle.loadString('assets/csv/vehicle-1-sync.csv');
    final csv = const CsvToListConverter(
      eol: '\n',
    ).convert(data).reversed.toList();
    final fuelLogs = <FuelLog>[];
    for (final row in csv) {
      final fuelLog = FuelLog(
        id: const Uuid().v1(),
        distance: fuelLogs.isEmpty
            ? 0
            : double.parse(row[1]) - fuelLogs.last.odometer,
        fuelAmount: double.parse(row[2]),
        fuelPrice: double.parse(row[13]),
        fuelType: FuelStationType.pb95,
        logDate: DateTime.parse(row[0]),
        odometer: double.parse(row[1]),
        isFull: int.parse(row[3]) == 1 ? true : false,
        vin: GlobalBlocs.settings.state.vin,
      );
      fuelLogs.add(fuelLog);
      await LocalDataStore.saveFuelLog(fuelLog);
    }
  }

  void updateTankSize(String input) {
    final value = double.tryParse(input);
    if (value != null) {
      emit(state.copyWith(settings: state.settings.copyWith(tankSize: value)));
      startTimer();
    }
  }

  void updateVin(String? input) {
    emit(state.copyWith(settings: state.settings.copyWith(vin: input)));
    startTimer();
  }

  void updateLeftFuel(double value) {
    emit(state.copyWith(settings: state.settings.copyWith(leftFuel: value)));
    startTimer();
  }

  void updateStats({
    required double fuelLeft,
    required double distance,
    required double fuelUsed,
  }) async {
    final tankSize = GlobalBlocs.settings.state.settings.tankSize;
    final leftFuel = tankSize * (fuelLeft / 100);
    final range = 100 * leftFuel / state.stats.refuelingConsumption;
    final totalDistance = state.stats.distance + distance;
    final totalFuelUsed = state.stats.fuelUsed + fuelUsed;
    await Fluttertoast.showToast(
      msg:
          'Pozostałe paliwo: $fuelLeft %,  Nowy zasięg: ${range.toStringAsFixed(0)} km',
      toastLength: Toast.LENGTH_LONG,
    );
    emit(
      state.copyWith(
        stats: state.stats.copyWith(
          range: range,
          distance: totalDistance,
          fuelUsed: totalFuelUsed,
        ),
      ),
    );
    await saveStats();
  }

  void updateRefuelingConsumption(double consumption) async {
    emit(
      state.copyWith(
        stats: state.stats.copyWith(
          refuelingConsumption: consumption.isNaN ? 0.0 : consumption,
        ),
      ),
    );

    await saveStats();
  }

  void updateFuelType(FuelType? fuelType) {
    if (fuelType != null) {
      emit(
        state.copyWith(settings: state.settings.copyWith(fuelType: fuelType)),
      );
      startTimer();
    }
  }

  void startTimer() {
    saveTimer?.cancel();
    saveTimer = Timer(const Duration(seconds: 2), saveSettings);
  }
}
