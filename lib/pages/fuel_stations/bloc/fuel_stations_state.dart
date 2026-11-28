import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:smart_car_old/models/gas_stations/gas_station.dart';
import 'package:smart_car_old/models/overpass/overpass_query.dart';

part 'fuel_stations_state.freezed.dart';

@freezed
abstract class FuelStationsState with _$FuelStationsState {
  factory FuelStationsState({
    @Default([]) List<GasStation> gasStations,
    @Default(FuelStationType.pb95) FuelStationType fuelType,
    QueryLocation? location,
    @Default(false) bool isLoading,
  }) = _FuelStationsState;
}
