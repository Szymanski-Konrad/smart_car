import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:smart_car_old/features/trip_analysis/driving_style_scorer.dart';

part 'trip_analysis.freezed.dart';
part 'trip_analysis.g.dart';

/// Driving behaviour category \u2014 stored as string (enum name) for JSON safety.
enum InsightCategory { braking, acceleration, rpm, idle, speed, anticipation }

extension InsightCategoryExtension on InsightCategory {
  String get label {
    switch (this) {
      case InsightCategory.braking:
        return 'Hamowanie';
      case InsightCategory.acceleration:
        return 'Przyspieszanie';
      case InsightCategory.rpm:
        return 'Obroty silnika';
      case InsightCategory.idle:
        return 'Bieg ja\u0142owy';
      case InsightCategory.speed:
        return 'Sta\u0142o\u015b\u0107 pr\u0119dko\u015bci';
      case InsightCategory.anticipation:
        return 'Antycypacja';
    }
  }
}

/// A single actionable driver suggestion derived from trip data.
@freezed
abstract class TripInsight with _$TripInsight {
  const factory TripInsight({
    /// InsightCategory.name stored as string.
    required String category,

    /// Lower number = higher priority (1 = most important).
    required int priority,

    /// Human-readable message in Polish.
    required String message,

    /// Estimated score impact (0\u2013100 scale component points affected).
    @Default(0.0) double impactScore,
  }) = _TripInsight;

  factory TripInsight.fromJson(Map<String, dynamic> json) =>
      _$TripInsightFromJson(json);
}

extension TripInsightExtension on TripInsight {
  InsightCategory get insightCategory => InsightCategory.values.firstWhere(
    (e) => e.name == category,
    orElse: () => InsightCategory.braking,
  );
}

/// Complete post-trip analysis attached to a [TripSummary].
@freezed
abstract class TripAnalysis with _$TripAnalysis {
  const factory TripAnalysis({
    /// Multi-dimensional driving style score.
    required DrivingStyleScore score,

    /// RouteType.name stored as string.
    required String routeType,

    /// Fuel efficiency vs personal average for same route type (positive = better).
    /// Null when not enough history is available.
    double? efficiencyDelta,

    /// Up to 3 prioritised suggestions for this trip.
    @Default([]) List<TripInsight> insights,
  }) = _TripAnalysis;

  factory TripAnalysis.fromJson(Map<String, dynamic> json) =>
      _$TripAnalysisFromJson(json);
}
