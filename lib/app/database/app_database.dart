import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

class VehicleCostEntries extends Table {
  TextColumn get id => text()();
  DateTimeColumn get date => dateTime()();
  RealColumn get amount => real()();
  TextColumn get category => text()();
  TextColumn get note => text().nullable()();
  RealColumn get odometer => real().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

class VehicleReminders extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get type => text()();
  DateTimeColumn get dueDate => dateTime().nullable()();
  RealColumn get dueOdometer => real().nullable()();
  BoolColumn get done => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [VehicleCostEntries, VehicleReminders])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
    },
  );

  Future<void> upsertVehicleCost(VehicleCostEntriesCompanion entry) {
    return into(vehicleCostEntries).insertOnConflictUpdate(entry);
  }

  Future<void> upsertVehicleReminder(VehicleRemindersCompanion reminder) {
    return into(vehicleReminders).insertOnConflictUpdate(reminder);
  }

  Future<List<VehicleCostEntry>> getAllVehicleCosts() {
    return (select(vehicleCostEntries)
          ..orderBy([(tbl) => OrderingTerm.desc(tbl.date)]))
        .get();
  }

  Future<List<VehicleReminder>> getAllVehicleReminders() {
    return (select(vehicleReminders)
          ..orderBy([(tbl) => OrderingTerm.asc(tbl.done)]))
        .get();
  }

  Future<int> deleteVehicleCostById(String id) {
    return (delete(vehicleCostEntries)..where((tbl) => tbl.id.equals(id))).go();
  }

  Future<int> deleteVehicleReminderById(String id) {
    return (delete(vehicleReminders)..where((tbl) => tbl.id.equals(id))).go();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'smart_car.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
