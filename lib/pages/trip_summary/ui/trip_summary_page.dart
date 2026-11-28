import 'package:flutter/material.dart';
import 'package:smart_car_old/app/navigation/routes.dart';
import 'package:smart_car_old/features/trip_analysis/trip_analysis.dart';
import 'package:smart_car_old/models/trip_summary/trip_summary.dart';
import 'package:smart_car_old/pages/trip_summary/bloc/trip_summary_cubit.dart';
import 'package:smart_car_old/pages/trip_summary/bloc/trip_summary_state.dart';
import 'package:smart_car_old/utils/scoped_bloc_builder.dart';
import 'package:smart_car_old/utils/ui/loading_view.dart';

class TripSummaryPage extends StatelessWidget {
  const TripSummaryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ScopedBlocBuilder<TripSummaryCubit, TripSummaryState>(
      create: (_) => TripSummaryCubit(),
      builder: (context, state, cubit) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Zapisane przejazdy'),
            actions: [
              IconButton(
                icon: const Icon(Icons.drive_eta),
                tooltip: 'Profil kierowcy',
                onPressed: () =>
                    Navigator.pushNamed(context, SharedRoutes.driverProfile),
              ),
            ],
          ),
          body: state.isLoading
              ? const LoadingView()
              : _buildContent(context, state, cubit),
        );
      },
    );
  }

  Widget _buildContent(
    BuildContext context,
    TripSummaryState state,
    TripSummaryCubit cubit,
  ) {
    return SingleChildScrollView(
      child: Column(
        children: [
          TripSummaryCard(trips: state.trips),
          const SizedBox(height: 32.0),
          ...state.trips.reversed.map((trip) => TripCard(trip: trip)),
        ],
      ),
    );
  }
}

class TripCard extends StatelessWidget {
  const TripCard({super.key, required this.trip});

  final TripSummary trip;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.0),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Przejazd:'),
                        const SizedBox(height: 16.0),
                        _buildIconText(trip.distanceFormat, Icons.route),
                        _buildIconText(
                          trip.fuelLevelFormat,
                          Icons.difference_rounded,
                        ),
                        _buildIconText(
                          trip.avgFuelConsumptionFormat,
                          Icons.local_gas_station,
                        ),
                        _buildIconText(
                          trip.fuelUsedFormat,
                          Icons.local_fire_department_sharp,
                        ),
                        _buildIconText(
                          trip.fuelPriceFormat,
                          Icons.attach_money,
                        ),
                        _buildIconText(trip.savedCarboFormat, Icons.co2),
                        _buildIconText(trip.producedCarboFormat, Icons.co2),
                        if (trip.fuelDiff > 0)
                          _buildIconText(
                            trip.fuelDiffFormat,
                            Icons.battery_full_rounded,
                          ),
                        if (trip.fuelDiff > 0)
                          _buildIconText(
                            trip.fuelRatioFormat,
                            Icons.aspect_ratio,
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildIconText(
                          trip.dateTimeFormat,
                          Icons.calendar_today,
                        ),
                        _buildIconText(trip.avgSpeedFormat, Icons.speed),
                        _buildIconText(trip.totalTimeFormat, Icons.timelapse),
                        _buildIconText(
                          trip.driveTimeFormat,
                          Icons.time_to_leave,
                        ),
                        _buildIconText(trip.idleTimeFormat, Icons.sports_score),
                      ],
                    ),
                  ),
                ],
              ),
              if (trip.analysis != null)
                _TripAnalysisSection(analysis: trip.analysis!),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconText(String text, IconData icon) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon), const SizedBox(width: 8.0), Text(text)],
    );
  }
}

class TripSummaryCard extends StatelessWidget {
  const TripSummaryCard({super.key, required this.trips});

  final List<TripSummary> trips;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.0)),
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Center(child: Text('Podsumowanie (${trips.length} przejazdy)')),
            const SizedBox(height: 16.0),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Łącznie'),
                      const SizedBox(height: 16.0),
                      _buildIconText(
                        trips.totalFuelFormatted(),
                        Icons.local_gas_station,
                      ),
                      _buildIconText(
                        trips.totalDistanceFormatted(),
                        Icons.add_road,
                      ),
                      _buildIconText(
                        trips.totalCarboProducedFormatted(),
                        Icons.co2,
                      ),
                      _buildIconText(
                        trips.totalCarboSavedFormatted(),
                        Icons.co2,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Średnio'),
                      const SizedBox(height: 16.0),
                      _buildIconText(
                        trips.averageDistanceFormatted(),
                        Icons.add_road,
                      ),
                      _buildIconText(
                        trips.averageSpeedFormatted(),
                        Icons.speed,
                      ),
                      _buildIconText(
                        trips.consumptionFormatted(),
                        Icons.local_gas_station,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIconText(String text, IconData icon) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [Icon(icon), const SizedBox(width: 8.0), Text(text)],
    );
  }
}

class _TripAnalysisSection extends StatelessWidget {
  const _TripAnalysisSection({required this.analysis});

  final TripAnalysis analysis;

  double? _v(double v) {
    if (!v.isFinite || v < 0) return null;
    return v.clamp(0.0, 100.0);
  }

  Color _colorFor(BuildContext context, double v) {
    final cs = Theme.of(context).colorScheme;
    if (v < 40) return cs.error;
    if (v < 70) return cs.tertiary;
    return cs.primary;
  }

  IconData _iconForCategory(String category) {
    switch (category) {
      case 'braking':
        return Icons.do_not_touch;
      case 'acceleration':
        return Icons.speed;
      case 'rpm':
        return Icons.tune;
      case 'idle':
        return Icons.sports_score;
      case 'speed':
        return Icons.linear_scale;
      case 'anticipation':
        return Icons.visibility;
      default:
        return Icons.info_outline;
    }
  }

  Widget _scoreRow(
    BuildContext context, {
    required String label,
    required IconData icon,
    required double? score,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = score == null
        ? cs.onSurfaceVariant
        : _colorFor(context, score);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            Text(
              score == null ? '--' : score.toStringAsFixed(0),
              style: tt.labelLarge?.copyWith(
                fontWeight: FontWeight.w900,
                color: cs.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: score == null ? 0 : (score / 100.0).clamp(0.0, 1.0),
            minHeight: 8,
            color: score == null ? cs.surfaceContainerHighest : color,
            backgroundColor: cs.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final s = analysis.score;
    final overall = _v(s.overall);
    final overallColor = overall == null
        ? cs.onSurfaceVariant
        : _colorFor(context, overall);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.drive_eta, color: cs.secondary, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Styl jazdy',
                      style: tt.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    overall == null ? '--' : overall.toStringAsFixed(0),
                    style: tt.titleLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: overallColor,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '/100',
                    style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _scoreRow(
                context,
                label: 'Hamowanie',
                icon: Icons.do_not_touch,
                score: _v(s.brakingScore),
              ),
              const SizedBox(height: 6),
              _scoreRow(
                context,
                label: 'Przyspieszanie',
                icon: Icons.speed,
                score: _v(s.accelerationScore),
              ),
              const SizedBox(height: 6),
              _scoreRow(
                context,
                label: 'Antycypacja',
                icon: Icons.visibility,
                score: _v(s.anticipationScore),
              ),
              const SizedBox(height: 6),
              _scoreRow(
                context,
                label: 'Obroty silnika',
                icon: Icons.tune,
                score: _v(s.rpmManagementScore),
              ),
              const SizedBox(height: 6),
              _scoreRow(
                context,
                label: 'Sta\u0142o\u015b\u0107 pr\u0119dko\u015bci',
                icon: Icons.linear_scale,
                score: _v(s.speedConsistencyScore),
              ),
              if (analysis.efficiencyDelta != null) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      analysis.efficiencyDelta! >= 0
                          ? Icons.trending_up
                          : Icons.trending_down,
                      size: 16,
                      color: analysis.efficiencyDelta! >= 0
                          ? cs.primary
                          : cs.error,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        analysis.efficiencyDelta! >= 0
                            ? 'Spalanie o ${analysis.efficiencyDelta!.abs().toStringAsFixed(1)} l/100km lepsze ni\u017c \u015brednio'
                            : 'Spalanie o ${analysis.efficiencyDelta!.abs().toStringAsFixed(1)} l/100km gorsze ni\u017c \u015brednio',
                        style: tt.bodySmall?.copyWith(
                          color: analysis.efficiencyDelta! >= 0
                              ? cs.primary
                              : cs.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (analysis.insights.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Wskaz\u00f3wki',
                  style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                ...analysis.insights.map(
                  (insight) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          _iconForCategory(insight.category),
                          size: 16,
                          color: cs.tertiary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(insight.message, style: tt.bodySmall),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
