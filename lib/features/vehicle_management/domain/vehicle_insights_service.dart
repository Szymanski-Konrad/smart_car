import 'package:smart_car_old/models/fuel_logs/fuel_log.dart';
import 'package:smart_car_old/models/gas_stations/gas_station.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';

enum StatsInterval {
  last7Days,
  last30Days,
  last90Days,
  yearToDate,
  allTime,
  custom,
}

class TimeWindow {
  const TimeWindow({
    required this.start,
    required this.end,
  });

  final DateTime start;
  final DateTime end;

  bool contains(DateTime value) {
    return !value.isBefore(start) && !value.isAfter(end);
  }

  static TimeWindow fromInterval({
    required StatsInterval interval,
    required DateTime now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final atEndOfNow = DateTime(
      now.year,
      now.month,
      now.day,
      23,
      59,
      59,
      999,
    );

    switch (interval) {
      case StatsInterval.last7Days:
        return TimeWindow(
          start: atEndOfNow.subtract(const Duration(days: 6)),
          end: atEndOfNow,
        );
      case StatsInterval.last30Days:
        return TimeWindow(
          start: atEndOfNow.subtract(const Duration(days: 29)),
          end: atEndOfNow,
        );
      case StatsInterval.last90Days:
        return TimeWindow(
          start: atEndOfNow.subtract(const Duration(days: 89)),
          end: atEndOfNow,
        );
      case StatsInterval.yearToDate:
        return TimeWindow(start: DateTime(now.year, 1, 1), end: atEndOfNow);
      case StatsInterval.allTime:
        return TimeWindow(
          start: DateTime(1970, 1, 1),
          end: atEndOfNow,
        );
      case StatsInterval.custom:
        if (customStart == null || customEnd == null) {
          throw ArgumentError(
            'customStart and customEnd are required for custom interval',
          );
        }
        return TimeWindow(start: customStart, end: customEnd);
    }
  }
}

enum VehicleCostCategory {
  service,
  tyres,
  insurance,
  parking,
  toll,
  wash,
  other,
}

class VehicleCostEntry {
  const VehicleCostEntry({
    required this.id,
    required this.date,
    required this.amount,
    required this.category,
    this.note,
    this.odometer,
  });

  final String id;
  final DateTime date;
  final double amount;
  final VehicleCostCategory category;
  final String? note;
  final double? odometer;
}

enum VehicleReminderType {
  tyreChange,
  serviceInspection,
  technicalInspection,
  insurance,
  custom,
}

class VehicleReminder {
  const VehicleReminder({
    required this.id,
    required this.title,
    required this.type,
    this.dueDate,
    this.dueOdometer,
    this.done = false,
  });

  final String id;
  final String title;
  final VehicleReminderType type;
  final DateTime? dueDate;
  final double? dueOdometer;
  final bool done;

  bool isDue({required DateTime now, required double currentOdometer}) {
    if (done) return false;

    final dueByDate = dueDate != null && !dueDate!.isAfter(now);
    final dueByMileage =
        dueOdometer != null && currentOdometer >= dueOdometer!;

    return dueByDate || dueByMileage;
  }
}

class VehicleProfile {
  const VehicleProfile({
    required this.vin,
    required this.currentOdometer,
    required this.tankSize,
    this.displayName,
    this.targetConsumptionLPer100Km,
    this.fuelLeftPercent,
  });

  final String vin;
  final String? displayName;
  final double currentOdometer;
  final double tankSize;
  final double? targetConsumptionLPer100Km;
  final double? fuelLeftPercent;
}

class VehicleStatsSnapshot {
  const VehicleStatsSnapshot({
    required this.interval,
    required this.window,
    required this.refuelCount,
    required this.tripCount,
    required this.fuelVolume,
    required this.fuelSpend,
    required this.otherSpend,
    required this.tripDistance,
    required this.estimatedRange,
    required this.avgFuelPriceByType,
    required this.dueReminders,
  });

  final StatsInterval interval;
  final TimeWindow window;
  final int refuelCount;
  final int tripCount;
  final double fuelVolume;
  final double fuelSpend;
  final double otherSpend;
  final double tripDistance;
  final double estimatedRange;
  final Map<FuelStationType, double> avgFuelPriceByType;
  final List<VehicleReminder> dueReminders;

  double get totalSpend => fuelSpend + otherSpend;

  double get avgFuelPrice => fuelVolume > 0 ? fuelSpend / fuelVolume : 0;

  double get avgFuelConsumption =>
      tripDistance > 0 ? fuelVolume * 100 / tripDistance : 0;

  double get spendPerKm => tripDistance > 0 ? totalSpend / tripDistance : 0;
}

abstract class VehicleInsightsService {
  static VehicleStatsSnapshot buildSnapshot({
    required VehicleProfile profile,
    required List<FuelLog> fuelLogs,
    required List<TripSummary> trips,
    required List<VehicleCostEntry> costs,
    required List<VehicleReminder> reminders,
    required StatsInterval interval,
    required DateTime now,
    DateTime? customStart,
    DateTime? customEnd,
  }) {
    final window = TimeWindow.fromInterval(
      interval: interval,
      now: now,
      customStart: customStart,
      customEnd: customEnd,
    );

    final scopedFuelLogs = fuelLogs
        .where((item) => window.contains(item.logDate))
        .toList();
    final scopedTrips = trips
        .where((item) => window.contains(item.endTripTime))
        .toList();
    final scopedCosts =
        costs.where((item) => window.contains(item.date)).toList();

    final fuelVolume = scopedFuelLogs.fold<double>(
      0,
      (sum, item) => sum + item.fuelAmount,
    );
    final fuelSpend = scopedFuelLogs.fold<double>(
      0,
      (sum, item) => sum + item.totalCost,
    );
    final otherSpend = scopedCosts.fold<double>(
      0,
      (sum, item) => sum + item.amount,
    );
    final tripDistance = scopedTrips.fold<double>(
      0,
      (sum, item) => sum + item.distance,
    );

    final measuredConsumption =
      fuelVolume > 0 && tripDistance > 0
      ? fuelVolume * 100 / tripDistance
      : 0.0;

    final tripAvgSamples = scopedTrips
      .map((trip) => trip.avgFuelConsumption)
      .where((value) => value > 0)
      .toList();

    final fallbackTripAverage = tripAvgSamples.isEmpty
      ? 0.0
      : tripAvgSamples.fold<double>(0, (sum, value) => sum + value) /
          tripAvgSamples.length;

    final consumptionForRange = measuredConsumption > 0
      ? measuredConsumption
      : (fallbackTripAverage > 0
          ? fallbackTripAverage
          : profile.targetConsumptionLPer100Km);

    final estimatedRange = estimateRemainingRange(
      tankSize: profile.tankSize,
      fuelLeftPercent: profile.fuelLeftPercent,
      avgConsumption: consumptionForRange,
    );

    final dueReminders = reminders
        .where(
          (item) =>
              item.isDue(now: now, currentOdometer: profile.currentOdometer),
        )
        .toList();

    return VehicleStatsSnapshot(
      interval: interval,
      window: window,
      refuelCount: scopedFuelLogs.length,
      tripCount: scopedTrips.length,
      fuelVolume: fuelVolume,
      fuelSpend: fuelSpend,
      otherSpend: otherSpend,
      tripDistance: tripDistance,
      estimatedRange: estimatedRange,
      avgFuelPriceByType: averageFuelPriceByType(scopedFuelLogs),
      dueReminders: dueReminders,
    );
  }

  static double estimateRemainingRange({
    required double tankSize,
    required double? fuelLeftPercent,
    required double? avgConsumption,
  }) {
    if (tankSize <= 0 || fuelLeftPercent == null || fuelLeftPercent < 0) {
      return 0;
    }
    if (avgConsumption == null || avgConsumption <= 0) {
      return 0;
    }

    final fuelLeftLiters = tankSize * fuelLeftPercent / 100;
    return (fuelLeftLiters * 100) / avgConsumption;
  }

  static Map<FuelStationType, double> averageFuelPriceByType(
    Iterable<FuelLog> logs,
  ) {
    final grouped = <FuelStationType, List<double>>{};

    for (final log in logs) {
      grouped.putIfAbsent(log.fuelType, () => <double>[]).add(log.fuelPrice);
    }

    return grouped.map((type, prices) {
      final avg = prices.fold<double>(0, (sum, v) => sum + v) / prices.length;
      return MapEntry(type, avg);
    });
  }

  static GasStation? cheapestStationForType({
    required Iterable<GasStation> stations,
    required FuelStationType type,
  }) {
    GasStation? cheapest;
    double? cheapestPrice;

    for (final station in stations) {
      final price = station.fuelPrice(type);
      if (price == null || price <= 0) continue;
      if (cheapest == null || price < (cheapestPrice ?? double.infinity)) {
        cheapest = station;
        cheapestPrice = price;
      }
    }

    return cheapest;
  }
}
