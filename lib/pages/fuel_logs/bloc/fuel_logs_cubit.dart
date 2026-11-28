import 'package:bloc/bloc.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/navigation/navigation.dart';
import 'package:smart_car_old/app/navigation/routes.dart';
import 'package:smart_car_old/models/fuel_logs/fuel_log.dart';
import 'package:smart_car_old/pages/create_fuel_log/ui/create_fuel_log_page.dart';
import 'package:smart_car_old/pages/fuel_logs/bloc/fuel_logs_state.dart';
import 'package:smart_car_old/services/local_data_store.dart';

class FuelLogsCubit extends Cubit<FuelLogsState> {
  FuelLogsCubit() : super(FuelLogsState()) {
    fetchLogs();
  }

  Future<void> fetchLogs() async {
    emit(state.copyWith(isLoading: true));
    final results = await LocalDataStore.fetchFuelLogs();
    GlobalBlocs.settings.updateRefuelingConsumption(results.avgConsumption);
    emit(state.copyWith(
      logs: results,
      isLoading: false,
    ));
  }

  void createNewLog() {
    final argument = CreateFuelLogPageArgument(
      currentOdometer: state.logs.isEmpty ? 0.0 : state.logs.last.odometer,
      lastFuelPrice: state.logs.isEmpty ? 0.0 : state.logs.last.fuelPrice,
    );
    Navigation.instance.push(SharedRoutes.createFuelLog, arguments: argument);
  }

  Future<void> addLog(FuelLog log) async {
    await LocalDataStore.saveFuelLog(log);
    final logs = List<FuelLog>.from(state.logs);
    final index = logs.indexWhere((element) => element.id == log.id);
    if (index != -1) {
      logs.removeAt(index);
      logs.insert(index, log);
    } else {
      logs.add(log);
    }
    emit(state.copyWith(logs: logs));
  }

  Future<void> editLog(FuelLog log) async {
    await LocalDataStore.saveFuelLog(log);
    final logs = List<FuelLog>.from(state.logs);
    final index = logs.indexWhere((element) => element.id == log.id);
    if (index != -1) {
      logs.removeAt(index);
      logs.insert(index, log);
      emit(state.copyWith(logs: logs));
    }
  }
}
