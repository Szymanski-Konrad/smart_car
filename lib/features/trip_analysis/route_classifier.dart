/// Classifies a trip's road type based on time spent in each speed band.
enum RouteType { urban, suburban, highway, mixed }

extension RouteTypeExtension on RouteType {
  String get label {
    switch (this) {
      case RouteType.urban:
        return 'Miasto';
      case RouteType.suburban:
        return 'Podmiejska';
      case RouteType.highway:
        return 'Trasa';
      case RouteType.mixed:
        return 'Mieszana';
    }
  }

  static RouteType fromJson(String value) => RouteType.values.firstWhere(
    (e) => e.name == value,
    orElse: () => RouteType.mixed,
  );
}

abstract class RouteClassifier {
  /// Classifies route type based on seconds spent in each speed band.
  ///
  /// Urban:    speed < 40 km/h
  /// Suburban: 40–80 km/h
  /// Highway:  > 80 km/h
  static RouteType classify({
    required int urbanSeconds,
    required int suburbanSeconds,
    required int highwaySeconds,
  }) {
    final total = urbanSeconds + suburbanSeconds + highwaySeconds;
    if (total == 0) return RouteType.mixed;

    final urbanShare = urbanSeconds / total;
    final highwayShare = highwaySeconds / total;

    if (urbanShare >= 0.60) return RouteType.urban;
    if (highwayShare >= 0.60) return RouteType.highway;
    if (urbanShare >= 0.40 && highwayShare < 0.20) return RouteType.suburban;
    return RouteType.mixed;
  }
}
