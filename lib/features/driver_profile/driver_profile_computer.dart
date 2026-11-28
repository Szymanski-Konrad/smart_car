import 'dart:math' as math;

import 'package:smart_car_old/features/driver_profile/driver_profile.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';

/// Computes a [DriverProfile] from the full trip history for a VIN.
/// Recomputed from scratch after every trip (batch, not online).
abstract class DriverProfileComputer {
  static DriverProfile compute(List<TripSummary> trips, String vin) {
    if (trips.isEmpty) {
      return DriverProfile(
        vin: vin,
        computedAt: DateTime.now(),
        tripCount: 0,
      );
    }

    // Sort oldest \u2192 newest
    final sorted = List<TripSummary>.from(trips)
      ..sort((a, b) => a.startTripTime.compareTo(b.startTripTime));

    // ---- Recent scores for sparkline ----
    final scoredTrips = sorted
        .where((t) => t.analysis != null)
        .map((t) => t.analysis!.score.overall)
        .toList();
    final recentScores =
        scoredTrips.length > 10
        ? scoredTrips.sublist(scoredTrips.length - 10)
        : List<double>.from(scoredTrips);

    // ---- Trend: last 5 vs previous 5 scored trips ----
    String trend = 'stable';
    if (scoredTrips.length >= 10) {
      final last5 = scoredTrips.sublist(scoredTrips.length - 5);
      final prev5 = scoredTrips.sublist(
        scoredTrips.length - 10,
        scoredTrips.length - 5,
      );
      final last5Avg = _mean(last5);
      final prev5Avg = _mean(prev5);
      if (last5Avg > prev5Avg + 3) {
        trend = 'improving';
      } else if (last5Avg < prev5Avg - 3) {
        trend = 'declining';
      }
    }

    // ---- Top weak areas from last 20 trips with analysis ----
    final insightCounts = <String, int>{};
    for (final trip in sorted.reversed
        .where((t) => t.analysis != null)
        .take(20)) {
      for (final insight in trip.analysis!.insights) {
        insightCounts[insight.category] =
            (insightCounts[insight.category] ?? 0) + 1;
      }
    }
    final topWeakAreas = (insightCounts.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value)))
        .take(3)
        .map((e) => e.key)
        .toList();

    // ---- Baselines by route type ----
    final urbanTrips = sorted
        .where((t) => t.analysis?.routeType == 'urban')
        .toList();
    final highwayTrips = sorted
        .where((t) => t.analysis?.routeType == 'highway')
        .toList();

    return DriverProfile(
      vin: vin,
      computedAt: DateTime.now(),
      tripCount: sorted.length,
      overallBaseline: _computeBaseline(sorted),
      urbanBaseline:
          urbanTrips.length >= 3 ? _computeBaseline(urbanTrips) : null,
      highwayBaseline:
          highwayTrips.length >= 3 ? _computeBaseline(highwayTrips) : null,
      topWeakAreas: topWeakAreas,
      recentScores: recentScores,
      trend: trend,
    );
  }

  static DriverBaseline _computeBaseline(List<TripSummary> trips) {
    final n = trips.length;

    double dist(TripSummary t) => t.distance > 0 ? t.distance : 1.0;
    double secs(TripSummary t) {
      final s = t.tripSeconds + t.idleTripSeconds;
      return s > 0 ? s.toDouble() : 1.0;
    }

    final scores = trips
        .map((t) => t.analysis?.score.overall ?? 0.0)
        .toList();
    final brakingPerKm = trips
        .map((t) => t.rapidBreakings / dist(t))
        .toList();
    final accDeccPerKm = trips.map((t) => t.accDecc / dist(t)).toList();
    final rapidAccPerKm = trips
        .map((t) => t.rapidAccelerations / dist(t))
        .toList();
    final overRPMShare = trips
        .map((t) => t.overRPMDriveTime / secs(t))
        .toList();
    final idleShare = trips
        .map((t) => t.idleTripSeconds / secs(t))
        .toList();
    final fuels = trips
        .map((t) => t.avgFuelConsumption)
        .where((f) => f > 0)
        .toList();

    return DriverBaseline(
      tripCount: n,
      scoreMean: _mean(scores),
      scoreStd: _std(scores),
      brakingPerKmMean: _mean(brakingPerKm),
      brakingPerKmStd: _std(brakingPerKm),
      accDeccPerKmMean: _mean(accDeccPerKm),
      accDeccPerKmStd: _std(accDeccPerKm),
      rapidAccPerKmMean: _mean(rapidAccPerKm),
      rapidAccPerKmStd: _std(rapidAccPerKm),
      overRPMShareMean: _mean(overRPMShare),
      overRPMShareStd: _std(overRPMShare),
      idleShareMean: _mean(idleShare),
      idleShareStd: _std(idleShare),
      fuelMean: fuels.isEmpty ? 0 : _mean(fuels),
      fuelStd: fuels.isEmpty ? 0 : _std(fuels),
    );
  }

  static double _mean(List<double> v) {
    if (v.isEmpty) return 0;
    return v.reduce((a, b) => a + b) / v.length;
  }

  static double _std(List<double> v) {
    if (v.length < 2) return 0;
    final m = _mean(v);
    final variance = v
            .map((x) => math.pow(x - m, 2).toDouble())
            .reduce((a, b) => a + b) /
        v.length;
    return variance > 0 ? math.sqrt(variance) : 0;
  }
}
