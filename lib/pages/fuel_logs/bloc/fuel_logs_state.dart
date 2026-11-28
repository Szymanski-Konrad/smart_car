import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:smart_car_old/models/fuel_logs/fuel_log.dart';

part 'fuel_logs_state.freezed.dart';

@freezed
abstract class FuelLogsState with _$FuelLogsState {
  factory FuelLogsState({
    @Default([]) List<FuelLog> logs,
    @Default(false) bool isLoading,
  }) = _FuelLogsState;
}
