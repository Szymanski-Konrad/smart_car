import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:smart_car_old/features/vehicle_management/domain/vehicle_insights_service.dart';
import 'package:smart_car_old/models/fuel_logs/fuel_log.dart';
import 'package:smart_car_old/models/gas_stations/fuel_info.dart';
import 'package:smart_car_old/models/gas_stations/gas_station.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';

void main() {
  group('VehicleInsightsService', () {
    final now = DateTime(2026, 5, 31, 12, 0);

    final profile = VehicleProfile(
      vin: 'VIN123',
      currentOdometer: 152000,
      tankSize: 55,
      targetConsumptionLPer100Km: 7.0,
      fuelLeftPercent: 40,
    );

    final logs = <FuelLog>[
      FuelLog(
        id: 'f1',
        odometer: 151500,
        distance: 500,
        fuelAmount: 40,
        fuelPrice: 6.4,
        logDate: DateTime(2026, 5, 30),
        fuelType: FuelStationType.pb95,
      ),
      FuelLog(
        id: 'f2',
        odometer: 151000,
        distance: 600,
        fuelAmount: 42,
        fuelPrice: 6.2,
        logDate: DateTime(2026, 5, 10),
        fuelType: FuelStationType.pb95,
      ),
      FuelLog(
        id: 'f3',
        odometer: 145000,
        distance: 550,
        fuelAmount: 41,
        fuelPrice: 6.0,
        logDate: DateTime(2026, 2, 10),
        fuelType: FuelStationType.pb95,
      ),
    ];

    final trips = <TripSummary>[
      TripSummary(
        id: 't1',
        distance: 520,
        fuelUsed: 39,
        avgFuelConsumption: 7.5,
        startTripTime: DateTime(2026, 5, 29),
        endTripTime: DateTime(2026, 5, 30),
      ),
      TripSummary(
        id: 't2',
        distance: 610,
        fuelUsed: 43,
        avgFuelConsumption: 7.1,
        startTripTime: DateTime(2026, 5, 8),
        endTripTime: DateTime(2026, 5, 10),
      ),
      TripSummary(
        id: 't3',
        distance: 700,
        fuelUsed: 50,
        avgFuelConsumption: 7.2,
        startTripTime: DateTime(2026, 1, 31),
        endTripTime: DateTime(2026, 2, 10),
      ),
    ];

    final costs = <VehicleCostEntry>[
      VehicleCostEntry(
        id: 'c1',
        date: DateTime(2026, 5, 31),
        amount: 180,
        category: VehicleCostCategory.tyres,
      ),
      VehicleCostEntry(
        id: 'c2',
        date: DateTime(2026, 4, 15),
        amount: 320,
        category: VehicleCostCategory.service,
      ),
    ];

    final reminders = <VehicleReminder>[
      VehicleReminder(
        id: 'r1',
        title: 'Tyre change',
        type: VehicleReminderType.tyreChange,
        dueDate: DateTime(2026, 5, 20),
      ),
      VehicleReminder(
        id: 'r2',
        title: 'Oil service',
        type: VehicleReminderType.serviceInspection,
        dueOdometer: 151000,
      ),
      VehicleReminder(
        id: 'r3',
        title: 'Insurance',
        type: VehicleReminderType.insurance,
        dueDate: DateTime(2026, 7, 1),
      ),
    ];

    test('buildSnapshot aggregates 30-day stats and due reminders', () {
      final result = VehicleInsightsService.buildSnapshot(
        profile: profile,
        fuelLogs: logs,
        trips: trips,
        costs: costs,
        reminders: reminders,
        interval: StatsInterval.last30Days,
        now: now,
      );

      expect(result.refuelCount, 2);
      expect(result.tripCount, 2);
      expect(result.fuelVolume, 82);
      expect(result.tripDistance, 1130);
      expect(result.fuelSpend, closeTo((40 * 6.4) + (42 * 6.2), 0.0001));
      expect(result.otherSpend, 180);
      expect(result.totalSpend, closeTo(result.fuelSpend + 180, 0.0001));
      expect(result.avgFuelPriceByType[FuelStationType.pb95], closeTo(6.3, 0.001));
      expect(result.dueReminders.length, 2);
      expect(result.estimatedRange, greaterThan(0));
    });

    test('custom interval limits data correctly', () {
      final result = VehicleInsightsService.buildSnapshot(
        profile: profile,
        fuelLogs: logs,
        trips: trips,
        costs: costs,
        reminders: reminders,
        interval: StatsInterval.custom,
        now: now,
        customStart: DateTime(2026, 5, 25),
        customEnd: DateTime(2026, 5, 31, 23, 59, 59),
      );

      expect(result.refuelCount, 1);
      expect(result.tripCount, 1);
      expect(result.otherSpend, 180);
      expect(result.fuelVolume, 40);
    });

    test('estimateRemainingRange returns 0 for invalid input', () {
      final result = VehicleInsightsService.estimateRemainingRange(
        tankSize: 55,
        fuelLeftPercent: 40,
        avgConsumption: 0,
      );

      expect(result, 0);
    });

    test('finds cheapest station for selected fuel type', () {
      final stations = <GasStation>[
        GasStation(
          id: 1,
          coordinates: const LatLng(53.1, 22.1),
          fuelPrices: {
            FuelStationType.pb95: FuelInfo.price(6.49),
          },
          name: 'A',
        ),
        GasStation(
          id: 2,
          coordinates: const LatLng(53.2, 22.2),
          fuelPrices: {
            FuelStationType.pb95: FuelInfo.price(6.35),
          },
          name: 'B',
        ),
      ];

      final cheapest = VehicleInsightsService.cheapestStationForType(
        stations: stations,
        type: FuelStationType.pb95,
      );

      expect(cheapest?.id, 2);
    });
  });
}
