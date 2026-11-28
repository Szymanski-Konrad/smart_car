import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/app/blocs/driver_profile_cubit.dart';
import 'package:smart_car_old/pages/fuel_logs/bloc/fuel_logs_cubit.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_cubit.dart';
import 'package:smart_car_old/pages/machine_learning/bloc/dataset_cubit.dart';
import 'package:smart_car_old/pages/settings/bloc/settings_cubit.dart';

class GlobalBlocs {
  static final fuelLogs = FuelLogsCubit();
  static final settings = SettingsCubit()..loadSettings();
  static final learning = DatasetCubit();
  static final driverProfile = DriverProfileCubit()..loadProfile();
  static LiveDataCubit? _liveData;
  static LiveDataCubit get liveData {
    return _liveData ??= LiveDataCubit(
      address: null,
      fuelPrice: settings.state.settings.fuelPrice,
      tankSize: settings.state.settings.tankSize,
    );
  }

  static final List<BlocProvider> blocs = [
    BlocProvider<SettingsCubit>(create: (_) => settings, lazy: false),
    BlocProvider<FuelLogsCubit>(create: (_) => fuelLogs, lazy: false),
    BlocProvider<DatasetCubit>(create: (_) => learning, lazy: true),
    BlocProvider<DriverProfileCubit>(create: (_) => driverProfile, lazy: true),
    BlocProvider<LiveDataCubit>(create: (_) => liveData, lazy: true),
  ];
}
