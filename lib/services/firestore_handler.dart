import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:smart_car/app/blocs/global_bloc.dart';
import 'package:smart_car/features/driver_profile/driver_profile.dart';
import 'package:smart_car/features/trip_score/trip_dataset_model.dart';
import 'package:smart_car/models/fuel_logs/fuel_log.dart';
import 'package:smart_car/models/gas_stations/gas_station.dart';
import 'package:smart_car/models/trip_summary/trip_summary.dart';

abstract class FirestoreHandler {
  static const kStationsCollection = 'stations';
  static const kFuelLogCollection = 'fuelLogs';
  static const kTripSummaryCollection = 'tripSummary';
  static const kTripDatasetCollection = 'tripDataset';
  static const kDriverProfileCollection = 'driverProfiles';
  static const kChunkSize = 10;

  /// Save info about [station]
  static Future<void> saveStation(GasStation station) async {
    await FirebaseFirestore.instance
        .collection(kStationsCollection)
        .doc(station.id.toString())
        .set(station.toJson(), SetOptions(merge: true));
  }

  /// Update [station] price
  static Future<void> updateStationPrice({required GasStation station}) async {
    await FirebaseFirestore.instance
        .collection(kStationsCollection)
        .doc(station.id.toString())
        .set(station.toJson(), SetOptions(merge: true));
  }

  /// Get info about stations fetched from map
  static Future<List<GasStation>> getAllStations(List<String> ids) async {
    final chunks = (ids.length / kChunkSize).ceil();
    final stations = <GasStation>[];
    for (int i = 0; i < chunks; i++) {
      final end = (i + 1) * kChunkSize;
      final chunk = ids.sublist(
        i * kChunkSize,
        end <= ids.length ? end : ids.length,
      );
      final results = await getChunkStations(chunk);
      stations.addAll(results);
    }
    return stations;
  }

  /// Get up to 10 stations at once
  static Future<List<GasStation>> getChunkStations(List<String> ids) async {
    final query = await FirebaseFirestore.instance
        .collection(kStationsCollection)
        .where(FieldPath.documentId, whereIn: ids)
        .get();
    return query.docs.map(((e) => GasStation.fromJson(e.data()))).toList();
  }

  /// Save [fuelLog]
  static Future<void> saveFuelLog(FuelLog fuelLog) async {
    await FirebaseFirestore.instance
        .collection(kFuelLogCollection)
        .doc(fuelLog.id)
        .set(fuelLog.toJson(), SetOptions(merge: true));
  }

  /// Fetch all fuel logs for account
  static Future<List<FuelLog>> fetchFuelLogs() async {
    final vin = GlobalBlocs.settings.state.settings.vin;
    Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection(
      kFuelLogCollection,
    );

    if (vin != null && vin.isNotEmpty) {
      query = query.where('vin', isEqualTo: vin);
    }

    final results = await query.get();
    return results.docs.map((e) => FuelLog.fromJson(e.data())).toList();
  }

  /// Save [tripSummary] on server
  static Future<void> saveTripSummary(TripSummary tripSummary) async {
    await FirebaseFirestore.instance
        .collection(kTripSummaryCollection)
        .doc(tripSummary.id)
        .set(tripSummary.toJson());
  }

  /// Save [tripDataset] on server
  static Future<void> saveTripDataset(DatasetsDocument dataset) async {
    await FirebaseFirestore.instance
        .collection(kTripDatasetCollection)
        .doc(dataset.id)
        .set(dataset.toJson());
  }

  static Future<void> removeTripDataset(String id) async {
    await FirebaseFirestore.instance
        .collection(kTripDatasetCollection)
        .doc(id)
        .delete();
  }

  /// Fetch trip summaries for account
  static Future<List<TripSummary>> fetchTripSummaries() async {
    final vin = GlobalBlocs.settings.state.settings.vin;
    Query<Map<String, dynamic>> query = FirebaseFirestore.instance.collection(
      kTripSummaryCollection,
    );

    if (vin != null && vin.isNotEmpty) {
      query = query.where('vin', isEqualTo: vin);
    }

    final results = await query.get();
    return results.docs.map((e) => TripSummary.fromJson(e.data())).toList();
  }

  /// Fetch trip datasets
  static Future<List<DatasetsDocument>> fetchDatasets() async {
    final results = await FirebaseFirestore.instance
        .collection(kTripDatasetCollection)
        .get();

    return results.docs
        .map((e) => DatasetsDocument.fromJson(e.data()))
        .toList();
  }

  /// Save driver profile to Firestore (doc ID = VIN).
  static Future<void> saveDriverProfile(DriverProfile profile) async {
    await FirebaseFirestore.instance
        .collection(kDriverProfileCollection)
        .doc(profile.vin)
        .set(profile.toJson());
  }

  /// Fetch the driver profile for the current VIN. Returns null if not found.
  static Future<DriverProfile?> fetchDriverProfile() async {
    final vin = GlobalBlocs.settings.state.settings.vin;
    if (vin == null || vin.isEmpty) return null;
    final doc = await FirebaseFirestore.instance
        .collection(kDriverProfileCollection)
        .doc(vin)
        .get();
    if (!doc.exists) return null;
    return DriverProfile.fromJson(doc.data()!);
  }
}
