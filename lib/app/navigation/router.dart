import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:smart_car_old/app/navigation/routes.dart';
import 'package:smart_car_old/app.dart';
import 'package:smart_car_old/pages/create_fuel_log/ui/create_fuel_log_page.dart';
import 'package:smart_car_old/pages/device_search/ui/bonded_devices_page.dart';
import 'package:smart_car_old/pages/fuel_logs/ui/fuel_logs_page.dart';
import 'package:smart_car_old/pages/fuel_stations/ui/fuel_stations_page.dart';
import 'package:smart_car_old/pages/live_data/ui/live_data_page.dart';
import 'package:smart_car_old/pages/live_data/ui/all_pids_page.dart';
import 'package:smart_car_old/pages/settings/ui/settings_page.dart';
import 'package:smart_car_old/pages/station_details/ui/station_details_page.dart';
import 'package:smart_car_old/pages/data_logs/ui/data_logs_page.dart';
import 'package:smart_car_old/pages/driver_profile/ui/driver_profile_page.dart';
import 'package:smart_car_old/pages/saved_trips/ui/saved_trips_page.dart';

abstract class AppRouter {
  const AppRouter._();

  static Route<Object>? generate(RouteSettings settings) {
    return Platform.isIOS
        ? CupertinoPageRoute(builder: (_) => settings.page, settings: settings)
        : MaterialPageRoute(builder: (_) => settings.page, settings: settings);
  }
}

extension on RouteSettings {
  Widget get page {
    switch (name) {
      case SharedRoutes.liveData:
        return const LiveDataPage();
      case SharedRoutes.allPids:
        return const AllPidsPage();
      case SharedRoutes.selectBoundedDevice:
        return const SelectBondedDevicePage();
      case SharedRoutes.settings:
        return const SettingsPage();
      case SharedRoutes.fuelLogs:
        return const FuelLogsPage();
      case SharedRoutes.createFuelLog:
        return const CreateFuelLogPage();
      case SharedRoutes.fuelStations:
        return const FuelStationsPage();
      case SharedRoutes.stationDetails:
        return const StationDetailsPage();
      case SharedRoutes.dataLogs:
        return const DataLogsPage();
      case SharedRoutes.savedTrips:
        return const SavedTripsPage();
      case SharedRoutes.driverProfile:
        return const DriverProfilePage();
      default:
        return const App();
    }
  }
}
