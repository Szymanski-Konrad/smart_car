import 'package:smart_car_old/features/trip_analysis/route_classifier.dart';
import 'package:smart_car_old/features/trip_analysis/trip_analysis.dart';
import 'package:smart_car_old/models/trip_score_model.dart';

/// Generates up to [_maxInsights] prioritised suggestions from trip data.
abstract class InsightEngine {
  static const _maxInsights = 3;

  static List<TripInsight> analyze(
    TripScoreModel model,
    RouteType routeType,
  ) {
    final insights = <TripInsight>[];
    final distance = model.distance > 0 ? model.distance : 1.0;
    final totalSeconds = model.tripSeconds + model.idleTripSeconds;
    final safeSeconds = totalSeconds > 0 ? totalSeconds : 1;

    // 1. Hard braking — priority 1
    final hardPerKm = model.brakingHard / distance;
    if (hardPerKm > 0.3) {
      insights.add(
        TripInsight(
          category: InsightCategory.braking.name,
          priority: 1,
          message:
              'Twarde hamowania: ${model.brakingHard} razy. '
              'Hamuj wcze\u015bniej i \u0142agodniej \u2014 '
              'wyd\u0142u\u017cy to \u017cywotno\u015b\u0107 klock\u00f3w i obni\u017cy spalanie.',
          impactScore: (hardPerKm * 10).clamp(0, 20),
        ),
      );
    }

    // 2. Acc\u2192brake cycles \u2014 priority 1
    final accDeccPerKm = model.accDecc / distance;
    if (accDeccPerKm > 1.5) {
      insights.add(
        TripInsight(
          category: InsightCategory.anticipation.name,
          priority: 1,
          message:
              'Cz\u0119ste przyspieszanie i gwa\u0142towne hamowanie '
              '(${model.accDecc} razy na trasie). '
              'Utrzymuj wi\u0119kszy odst\u0119p \u2014 wyeliminujesz stop-and-go.',
          impactScore: (accDeccPerKm * 5).clamp(0, 15),
        ),
      );
    }

    // 3. Rapid accelerations \u2014 priority 2
    final rapidAccPerKm = model.rapidAccelerations / distance;
    if (rapidAccPerKm > 1.0) {
      insights.add(
        TripInsight(
          category: InsightCategory.acceleration.name,
          priority: 2,
          message:
              '${model.rapidAccelerations} gwa\u0142townych przyspiesze\u0144. '
              'P\u0142ynniejsze ruszanie mo\u017ce obni\u017cy\u0107 spalanie o 5\u201315\u00a0%.',
          impactScore: (rapidAccPerKm * 4).clamp(0, 12),
        ),
      );
    }

    // 4. Over-RPM driving \u2014 priority 2
    final overShare = model.overRPMDriveTime / safeSeconds;
    if (overShare > 0.30) {
      insights.add(
        TripInsight(
          category: InsightCategory.rpm.name,
          priority: 2,
          message:
              'Silnik pracowa\u0142 powy\u017cej optymalnych obrot\u00f3w przez '
              '${(overShare * 100).toStringAsFixed(0)}\u00a0% czasu. '
              'Wcze\u015bniejsze zmiany bieg\u00f3w poprawia efektywno\u015b\u0107.',
          impactScore: (overShare * 20).clamp(0, 15),
        ),
      );
    }

    // 5. Excessive idle \u2014 priority 2
    final idleShare = model.idleTripSeconds / safeSeconds;
    if (idleShare > 0.25) {
      insights.add(
        TripInsight(
          category: InsightCategory.idle.name,
          priority: 2,
          message:
              '${(idleShare * 100).toStringAsFixed(0)}\u00a0% czasu to postój na biegu ja\u0142owym. '
              'Wy\u0142\u0105czanie silnika na postojach >60\u00a0s '
              'obni\u017cy spalanie i emisj\u0119 CO\u2082.',
          impactScore: (idleShare * 10).clamp(0, 10),
        ),
      );
    }

    // 6. Speed variance on highway \u2014 priority 3
    if (routeType == RouteType.highway && model.speedStdDev > 20) {
      insights.add(
        TripInsight(
          category: InsightCategory.speed.name,
          priority: 3,
          message:
              'Du\u017ce wahania pr\u0119dko\u015bci na trasie szybkiego ruchu '
              '(\u03c3\u00a0=\u00a0${model.speedStdDev.toStringAsFixed(0)}\u00a0km/h). '
              'Sta\u0142a pr\u0119dko\u015b\u0107 obni\u017ca spalanie o 5\u201310\u00a0%.',
          impactScore: (model.speedStdDev / 5).clamp(0, 8),
        ),
      );
    }

    // 7. Jerk events \u2014 priority 3
    final jerkPerKm = model.jerkEvents / distance;
    if (jerkPerKm > 3) {
      insights.add(
        TripInsight(
          category: InsightCategory.acceleration.name,
          priority: 3,
          message:
              'Wyczuwalne szarpania (${model.jerkEvents} razy). '
              'P\u0142ynniejszy styl jazdy ograniczy zu\u017cycie mechaniczne pojazdu.',
          impactScore: (jerkPerKm * 2).clamp(0, 6),
        ),
      );
    }

    // Sort: lower priority number first, then higher impact score
    insights.sort((a, b) {
      final cmp = a.priority.compareTo(b.priority);
      if (cmp != 0) return cmp;
      return b.impactScore.compareTo(a.impactScore);
    });

    return insights.take(_maxInsights).toList();
  }
}
