import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:smart_car_old/features/trip_analysis/route_classifier.dart';
import 'package:smart_car_old/models/trip_score_model.dart';

part 'driving_style_scorer.freezed.dart';
part 'driving_style_scorer.g.dart';

/// Immutable per-trip driving style score with sub-category breakdown.
@freezed
abstract class DrivingStyleScore with _$DrivingStyleScore {
  const factory DrivingStyleScore({
    /// Weighted overall score (0–100).
    @Default(0) double overall,

    /// Penalty for hard/moderate braking events per km.
    @Default(0) double brakingScore,

    /// Penalty for rapid accelerations and jerk events per km.
    @Default(0) double accelerationScore,

    /// Penalty for acc→brake cycles (lack of anticipation) per km.
    @Default(0) double anticipationScore,

    /// Penalty for time spent above/below optimal RPM band.
    @Default(0) double rpmManagementScore,

    /// Penalty for speed variance (relevant on highway).
    @Default(0) double speedConsistencyScore,
  }) = _DrivingStyleScore;

  factory DrivingStyleScore.fromJson(Map<String, dynamic> json) =>
      _$DrivingStyleScoreFromJson(json);
}

/// Pure-function scorer — no ML, no training data required.
///
/// Weights: braking 25% · acceleration 20% · anticipation 20%
///          rpmManagement 20% · speedConsistency 15%
abstract class DrivingStyleScorer {
  static const _brakingWeight = 0.25;
  static const _accelWeight = 0.20;
  static const _anticipationWeight = 0.20;
  static const _rpmWeight = 0.20;
  static const _speedWeight = 0.15;

  /// Full post-trip score using route context.
  static DrivingStyleScore compute(TripScoreModel model, RouteType routeType) {
    final distance = model.distance > 0 ? model.distance : 1.0;
    final tripSeconds = (model.tripSeconds + model.idleTripSeconds) > 0
        ? (model.tripSeconds + model.idleTripSeconds)
        : 1;

    // --- Braking score (25%) ---
    final hardPerKm = model.brakingHard / distance;
    final moderatePerKm = model.brakingModerate / distance;
    final brakingPenalty =
        (hardPerKm / 0.5).clamp(0.0, 1.0) * 0.7 +
        (moderatePerKm / 2.0).clamp(0.0, 1.0) * 0.3;
    final brakingScore = _pct(1 - brakingPenalty);

    // --- Acceleration score (20%) ---
    final rapidAccPerKm = model.rapidAccelerations / distance;
    final jerkPerKm = model.jerkEvents / distance;
    final accelPenalty =
        (rapidAccPerKm / 2.0).clamp(0.0, 1.0) * 0.6 +
        (jerkPerKm / 4.0).clamp(0.0, 1.0) * 0.4;
    final accelerationScore = _pct(1 - accelPenalty);

    // --- Anticipation score (20%) — acc→brake cycles ---
    final accDeccPerKm = model.accDecc / distance;
    final anticipationScore = _pct(1 - (accDeccPerKm / 2.0).clamp(0.0, 1.0));

    // --- RPM management score (20%) ---
    final overShare = model.overRPMDriveTime / tripSeconds;
    final underShare = model.underRPMDriveTime / tripSeconds;
    final rpmPenalty = ((overShare + underShare) / 0.6).clamp(0.0, 1.0);
    final rpmManagementScore = _pct(1 - rpmPenalty);

    // --- Speed consistency score (15%) ---
    final stdDevWorst = routeType == RouteType.highway ? 25.0 : 30.0;
    final speedConsistencyScore = _pct(
      1 - (model.speedStdDev / stdDevWorst).clamp(0.0, 1.0),
    );

    // --- Overall weighted average ---
    final overall =
        brakingScore * _brakingWeight +
        accelerationScore * _accelWeight +
        anticipationScore * _anticipationWeight +
        rpmManagementScore * _rpmWeight +
        speedConsistencyScore * _speedWeight;

    return DrivingStyleScore(
      overall: _round(overall),
      brakingScore: _round(brakingScore),
      accelerationScore: _round(accelerationScore),
      anticipationScore: _round(anticipationScore),
      rpmManagementScore: _round(rpmManagementScore),
      speedConsistencyScore: _round(speedConsistencyScore),
    );
  }

  /// Live score during trip — classifies route type from accumulated band data.
  static DrivingStyleScore computeLive(TripScoreModel model) {
    final routeType = RouteClassifier.classify(
      urbanSeconds: model.urbanSeconds,
      suburbanSeconds: model.suburbanSeconds,
      highwaySeconds: model.highwaySeconds,
    );
    return compute(model, routeType);
  }

  static double _pct(double ratio) => (ratio * 100).clamp(0.0, 100.0);
  static double _round(double v) => double.parse(v.toStringAsFixed(1));
}
