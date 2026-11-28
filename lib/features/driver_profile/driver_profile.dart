import 'package:freezed_annotation/freezed_annotation.dart';

part 'driver_profile.freezed.dart';
part 'driver_profile.g.dart';

/// Per-metric baseline statistics for a route type (or overall).
@freezed
abstract class DriverBaseline with _$DriverBaseline {
  const factory DriverBaseline({
    @Default(0) int tripCount,

    // Overall driving style score
    @Default(0.0) double scoreMean,
    @Default(0.0) double scoreStd,

    // Braking events per km (uses rapidBreakings proxy for older trips)
    @Default(0.0) double brakingPerKmMean,
    @Default(0.0) double brakingPerKmStd,

    // Acc\u2192brake cycles per km
    @Default(0.0) double accDeccPerKmMean,
    @Default(0.0) double accDeccPerKmStd,

    // Rapid accelerations per km
    @Default(0.0) double rapidAccPerKmMean,
    @Default(0.0) double rapidAccPerKmStd,

    // Fraction of drive time above optimal RPM
    @Default(0.0) double overRPMShareMean,
    @Default(0.0) double overRPMShareStd,

    // Fraction of total trip time idling
    @Default(0.0) double idleShareMean,
    @Default(0.0) double idleShareStd,

    // Fuel consumption l/100km (only trips with valid fuel data)
    @Default(0.0) double fuelMean,
    @Default(0.0) double fuelStd,
  }) = _DriverBaseline;

  factory DriverBaseline.fromJson(Map<String, dynamic> json) =>
      _$DriverBaselineFromJson(json);
}

extension DriverBaselineExtension on DriverBaseline {
  bool get hasEnoughData => tripCount >= 3;
  bool get hasAnomalyData => tripCount >= 10;
}

/// Aggregated driver profile recomputed after every trip.
@freezed
abstract class DriverProfile with _$DriverProfile {
  const factory DriverProfile({
    required String vin,
    required DateTime computedAt,
    @Default(0) int tripCount,

    /// Baseline across all trips.
    DriverBaseline? overallBaseline,

    /// Baseline for urban trips only (route type \u2018urban\u2019).
    DriverBaseline? urbanBaseline,

    /// Baseline for highway trips only (route type \u2018highway\u2019).
    DriverBaseline? highwayBaseline,

    /// Most frequently flagged InsightCategory names (top weak areas).
    @Default([]) List<String> topWeakAreas,

    /// Last \u226410 overall DrivingStyleScore.overall values for sparkline.
    @Default([]) List<double> recentScores,

    /// \u2018improving\u2019 | \u2018stable\u2019 | \u2018declining\u2019
    @Default('stable') String trend,
  }) = _DriverProfile;

  factory DriverProfile.fromJson(Map<String, dynamic> json) =>
      _$DriverProfileFromJson(json);
}
