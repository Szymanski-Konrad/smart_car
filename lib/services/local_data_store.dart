import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/features/driver_profile/driver_profile.dart';
import 'package:smart_car_old/features/trip_score/trip_dataset_model.dart';
import 'package:smart_car_old/models/fuel_logs/fuel_log.dart';
import 'package:smart_car_old/models/gas_stations/gas_station.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';

/// Local, file-backed replacement for the former LocalDataStore.
///
/// Every collection is a single JSON array stored in
/// `<app documents>/smart_car_local_data/<collection>.json`. Writes go to a
/// `.tmp` file first and are then atomically renamed, so a crash during a
/// write cannot corrupt the previous snapshot.
abstract class LocalDataStore {
  static const directoryName = 'smart_car_local_data';
  static const kStationsCollection = 'stations';
  static const kFuelLogCollection = 'fuelLogs';
  static const kTripSummaryCollection = 'tripSummary';
  static const kTripDatasetCollection = 'tripDataset';
  static const kDriverProfileCollection = 'driverProfiles';
  static const kChunkSize = 10;

  static Future<Directory> _directory() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(p.join(documents.path, directoryName));
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  static Future<File> _file(String collection) async {
    final directory = await _directory();
    return File(p.join(directory.path, '$collection.json'));
  }

  static Future<List<Map<String, dynamic>>> _read(String collection) async {
    final file = await _file(collection);
    if (!await file.exists()) return <Map<String, dynamic>>[];

    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) {
        developer.log('$collection.json is not a JSON array; ignoring it',
            name: 'LocalDataStore');
        return <Map<String, dynamic>>[];
      }
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
    } catch (error, stack) {
      developer.log('Could not read $collection.json: $error',
          name: 'LocalDataStore', error: error, stackTrace: stack);
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> _write(
    String collection,
    List<Map<String, dynamic>> rows,
  ) async {
    final file = await _file(collection);
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(rows));
    await temporary.rename(file.path);
  }

  static Future<void> _upsert(
    String collection,
    String key,
    Map<String, dynamic> row,
  ) async {
    final rows = await _read(collection);
    rows.removeWhere((existing) => existing[key] == row[key]);
    rows.add(row);
    await _write(collection, rows);
  }

  static Future<void> _delete(String collection, String key, String value) async {
    final rows = await _read(collection);
    rows.removeWhere((existing) => existing[key] == value);
    await _write(collection, rows);
  }

  static String get _vin {
    final vin = GlobalBlocs.settings.state.settings.vin;
    return vin ?? '';
  }

  /// Save info about [station]
  static Future<void> saveStation(GasStation station) =>
      _upsert(kStationsCollection, 'id', station.toJson());

  /// Update [station] price
  static Future<void> updateStationPrice({required GasStation station}) =>
      saveStation(station);

  /// Get info about stations fetched from map
  static Future<List<GasStation>> getAllStations(List<String> ids) async {
    final stations = <GasStation>[];
    final chunks = (ids.length / kChunkSize).ceil();
    for (var i = 0; i < chunks; i++) {
      final end = (i + 1) * kChunkSize;
      final chunk = ids.sublist(i * kChunkSize, end > ids.length ? ids.length : end);
      stations.addAll(await getChunkStations(chunk));
    }
    return stations;
  }

  /// Get up to 10 stations at once
  static Future<List<GasStation>> getChunkStations(List<String> ids) async {
    final wanted = ids.toSet();
    final rows = await _read(kStationsCollection);
    return rows
        .where((row) => wanted.contains(row['id']?.toString()))
        .map((row) {
          try {
            return GasStation.fromJson(row);
          } catch (error, stack) {
            developer.log('Skipping corrupt station: $error',
                name: 'LocalDataStore', error: error, stackTrace: stack);
            return null;
          }
        })
        .whereType<GasStation>()
        .toList();
  }

  /// Save [fuelLog]
  static Future<void> saveFuelLog(FuelLog fuelLog) =>
      _upsert(kFuelLogCollection, 'id', fuelLog.toJson());

  /// Fetch all fuel logs for the current VIN
  static Future<List<FuelLog>> fetchFuelLogs() async {
    final vin = _vin;
    final rows = await _read(kFuelLogCollection);
    return rows
        .where((row) => vin.isEmpty || row['vin'] == vin)
        .map((row) {
          try {
            return FuelLog.fromJson(row);
          } catch (error, stack) {
            developer.log('Skipping corrupt fuel log: $error',
                name: 'LocalDataStore', error: error, stackTrace: stack);
            return null;
          }
        })
        .whereType<FuelLog>()
        .toList();
  }

  /// Save [tripSummary] locally
  static Future<void> saveTripSummary(TripSummary tripSummary) =>
      _upsert(kTripSummaryCollection, 'id', tripSummary.toJson());

  /// Save [tripDataset] locally
  static Future<void> saveTripDataset(DatasetsDocument dataset) =>
      _upsert(kTripDatasetCollection, 'id', dataset.toJson());

  static Future<void> removeTripDataset(String id) =>
      _delete(kTripDatasetCollection, 'id', id);

  /// Fetch trip summaries for the current VIN
  static Future<List<TripSummary>> fetchTripSummaries() async {
    final vin = _vin;
    final rows = await _read(kTripSummaryCollection);
    return rows
        .where((row) => vin.isEmpty || row['vin'] == vin)
        .map((row) {
          try {
            return TripSummary.fromJson(row);
          } catch (error, stack) {
            developer.log('Skipping corrupt trip summary: $error',
                name: 'LocalDataStore', error: error, stackTrace: stack);
            return null;
          }
        })
        .whereType<TripSummary>()
        .toList();
  }

  /// Fetch trip datasets
  static Future<List<DatasetsDocument>> fetchDatasets() async {
    final rows = await _read(kTripDatasetCollection);
    return rows
        .map((row) {
          try {
            return DatasetsDocument.fromJson(row);
          } catch (error, stack) {
            developer.log('Skipping corrupt dataset: $error',
                name: 'LocalDataStore', error: error, stackTrace: stack);
            return null;
          }
        })
        .whereType<DatasetsDocument>()
        .toList();
  }

  /// Save driver profile locally (key = VIN).
  static Future<void> saveDriverProfile(DriverProfile profile) =>
      _upsert(kDriverProfileCollection, 'vin', profile.toJson());

  /// Fetch the driver profile for the current VIN. Returns null if not found.
  static Future<DriverProfile?> fetchDriverProfile() async {
    final vin = _vin;
    if (vin.isEmpty) return null;
    final rows = await _read(kDriverProfileCollection);
    final row = rows.firstWhere(
      (candidate) => candidate['vin'] == vin,
      orElse: () => <String, dynamic>{},
    );
    if (row.isEmpty) return null;
    return DriverProfile.fromJson(row);
  }
}
