import 'dart:async';
import 'dart:convert';

import 'package:smart_car_old/models/gas_stations/gas_station.dart';
import 'package:smart_car_old/models/overpass/overpass_query.dart';
import 'package:smart_car_old/services/local_data_store.dart';
import 'package:smart_car_old/utils/logger.dart';
import 'package:xml/xml.dart';
import 'package:http/http.dart';

class OverpassApi {
  static const _apiUrl = 'overpass-api.de';
  static const _path = '/api/interpreter';

  /// Fetch gas stations in [radius] m around [center]
  static Future<List<GasStation>> fetchGasStationsAroundCenter(
    QueryLocation center, {
    double radius = 5000,
    Function()? onTimeout,
  }) async {
    final request = Request('GET', Uri.https(_apiUrl, _path));
    final filter = {'amenity': 'fuel'};
    request.bodyFields = _buildRequestBody(center, filter, radius);

    String? responseText;

    try {
      final response = await Client()
          .send(request)
          .timeout(const Duration(seconds: 5));

      responseText = await response.stream.bytesToString();
    } on TimeoutException catch (e) {
      Logger.logToFile(e);
      onTimeout?.call();
      return Future.value([]);
    } catch (e) {
      Logger.logToFile(e);
      return Future.value([]);
    }

    Map<String, dynamic>? responseJson;

    try {
      responseJson = jsonDecode(responseText) as Map<String, dynamic>;
    } catch (exception) {
      String error = '';
      final document = XmlDocument.parse(responseText);
      final paragraphs = document.findAllElements("p");

      for (var element in paragraphs) {
        if (element.value != null && element.value!.trim() != '') {
          error += element.value!.trim();
        }
      }

      return Future.error(error);
    }

    if (responseJson['elements'] == null) {
      return [];
    }

    List<ResponseLocation> resultList = [];

    for (var location in responseJson['elements'] as List<dynamic>) {
      final item = ResponseLocation.fromJson(location);
      if (item != null) {
        resultList.add(item);
      }
    }

    final stations = await _mapResultsToGasStations(resultList);

    return stations;
  }

  static Map<String, String> _buildRequestBody(
    QueryLocation center,
    Map<String, String> filter,
    double radius,
  ) {
    final query = OverpassQuery(
      output: 'json',
      timeout: 25,
      elements: [
        SetElement(
          queryType: 'node',
          tags: filter,
          area: LocationArea(
            longitude: center.longitude,
            latitude: center.latitude,
            radius: radius,
          ),
        ),
        SetElement(
          queryType: 'way',
          tags: filter,
          area: LocationArea(
            longitude: center.longitude,
            latitude: center.latitude,
            radius: radius,
          ),
        ),
        SetElement(
          queryType: 'relation',
          tags: filter,
          area: LocationArea(
            longitude: center.longitude,
            latitude: center.latitude,
            radius: radius,
          ),
        ),
      ],
    );

    return query.toMap();
  }

  static Future<List<GasStation>> _mapResultsToGasStations(
    List<ResponseLocation> locations,
  ) async {
    final gasStations = <GasStation>[];
    final ids = locations.map((e) => e.id.toString()).toList();
    final remoteStations = await LocalDataStore.getAllStations(ids);
    if (remoteStations.length == locations.length) {
      return remoteStations;
    }
    for (final location in locations) {
      final index = remoteStations.indexWhere(
        (element) => element.id == location.id,
      );
      if (index >= 0) {
        gasStations.add(remoteStations[index]);
      } else {
        gasStations.add(GasStation.fromLocation(location));
      }
    }

    return gasStations;
  }
}
