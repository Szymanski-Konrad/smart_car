import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/features/driver_profile/driver_profile.dart';
import 'package:smart_car_old/features/driver_profile/driver_profile_computer.dart';
import 'package:smart_car_old/services/local_data_store.dart';

class DriverProfileState {
  const DriverProfileState({this.isLoading = false, this.profile});

  final bool isLoading;
  final DriverProfile? profile;

  DriverProfileState copyWith({bool? isLoading, DriverProfile? profile}) {
    return DriverProfileState(
      isLoading: isLoading ?? this.isLoading,
      profile: profile ?? this.profile,
    );
  }
}

class DriverProfileCubit extends Cubit<DriverProfileState> {
  DriverProfileCubit() : super(const DriverProfileState());

  /// Loads the cached profile from local storage on app start.
  Future<void> loadProfile() async {
    emit(state.copyWith(isLoading: true));
    final profile = await LocalDataStore.fetchDriverProfile();
    emit(state.copyWith(isLoading: false, profile: profile));
  }

  /// Recomputes the profile from the full trip history and saves it.
  /// Called automatically after every trip ends.
  Future<void> computeAndSave() async {
    final trips = await LocalDataStore.fetchTripSummaries();
    if (trips.isEmpty) return;
    final vin = trips.first.vin ?? '';
    if (vin.isEmpty) return;
    final profile = DriverProfileComputer.compute(trips, vin);
    emit(state.copyWith(profile: profile));
    await LocalDataStore.saveDriverProfile(profile);
  }
}
