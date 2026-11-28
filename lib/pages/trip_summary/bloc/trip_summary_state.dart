import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';

part 'trip_summary_state.freezed.dart';

@freezed
abstract class TripSummaryState with _$TripSummaryState {
  const factory TripSummaryState({
    @Default([]) List<TripSummary> trips,
    @Default(0) double tankSize,
    @Default(false) bool isLoading,
  }) = _TripSummary;
}

extension TripSummaryStateExtension on TripSummaryState {}
