import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/app/blocs/driver_profile_cubit.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/features/driver_profile/driver_profile.dart';

class DriverProfilePage extends StatelessWidget {
  const DriverProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DriverProfileCubit, DriverProfileState>(
      bloc: GlobalBlocs.driverProfile,
      builder: (context, state) {
        return Scaffold(
          appBar: AppBar(title: const Text('Profil kierowcy')),
          body: state.isLoading
              ? const Center(child: CircularProgressIndicator())
              : state.profile == null
                  ? _buildEmpty(context)
                  : _buildProfile(context, state.profile!),
        );
      },
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.drive_eta_outlined,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Brak danych',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Profil kierowcy zostanie obliczony po ukończeniu pierwszego przejazdu.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfile(BuildContext context, DriverProfile profile) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HeaderCard(profile: profile),
          const SizedBox(height: 12),
          if (profile.overallBaseline != null &&
              profile.overallBaseline!.hasEnoughData) ...[
            _BaselineCard(
              title: 'Średnia ogólna',
              baseline: profile.overallBaseline!,
            ),
            const SizedBox(height: 12),
          ],
          if (profile.urbanBaseline != null &&
              profile.urbanBaseline!.hasEnoughData) ...[
            _BaselineCard(
              title: 'Trasy miejskie',
              baseline: profile.urbanBaseline!,
              icon: Icons.location_city,
            ),
            const SizedBox(height: 12),
          ],
          if (profile.highwayBaseline != null &&
              profile.highwayBaseline!.hasEnoughData) ...[
            _BaselineCard(
              title: 'Trasy szosowe',
              baseline: profile.highwayBaseline!,
              icon: Icons.route,
            ),
            const SizedBox(height: 12),
          ],
          if (profile.recentScores.isNotEmpty) ...[
            _SparklineCard(scores: profile.recentScores),
            const SizedBox(height: 12),
          ],
          if (profile.topWeakAreas.isNotEmpty) ...[
            _WeakAreasCard(areas: profile.topWeakAreas),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

// ── Header: overall score + grade + trend ──────────────────────────────────

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.profile});

  final DriverProfile profile;

  Color _colorFor(BuildContext context, double v) {
    final cs = Theme.of(context).colorScheme;
    if (v < 40) return cs.error;
    if (v < 70) return cs.tertiary;
    return cs.primary;
  }

  String _grade(double v) {
    if (v >= 90) return 'A+';
    if (v >= 80) return 'A';
    if (v >= 70) return 'B';
    if (v >= 60) return 'C';
    if (v >= 50) return 'D';
    return 'F';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final baseline = profile.overallBaseline;
    final mean = baseline?.scoreMean ?? 0;
    final scoreColor = _colorFor(context, mean);

    IconData trendIcon;
    Color trendColor;
    String trendLabel;
    switch (profile.trend) {
      case 'improving':
        trendIcon = Icons.trending_up;
        trendColor = cs.primary;
        trendLabel = 'Poprawa';
        break;
      case 'declining':
        trendIcon = Icons.trending_down;
        trendColor = cs.error;
        trendLabel = 'Spadek';
        break;
      default:
        trendIcon = Icons.trending_flat;
        trendColor = cs.tertiary;
        trendLabel = 'Stabilny';
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            // Big score circle
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: scoreColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    baseline == null
                        ? '--'
                        : mean.toStringAsFixed(0),
                    style: tt.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: scoreColor,
                    ),
                  ),
                  Text(
                    baseline == null ? '' : _grade(mean),
                    style: tt.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scoreColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Profil kierowcy',
                    style: tt.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Łącznie: ${profile.tripCount} przejazd\u00f3w',
                    style: tt.bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(trendIcon, size: 18, color: trendColor),
                      const SizedBox(width: 6),
                      Text(
                        trendLabel,
                        style: tt.labelMedium
                            ?.copyWith(color: trendColor),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Baseline card (overall / urban / highway) ─────────────────────────────

class _BaselineCard extends StatelessWidget {
  const _BaselineCard({
    required this.title,
    required this.baseline,
    this.icon = Icons.bar_chart,
  });

  final String title;
  final DriverBaseline baseline;
  final IconData icon;

  Color _colorFor(BuildContext context, double v) {
    final cs = Theme.of(context).colorScheme;
    if (v < 40) return cs.error;
    if (v < 70) return cs.tertiary;
    return cs.primary;
  }

  Widget _statRow(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 15, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          Text(value, style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final scoreColor = _colorFor(context, baseline.scoreMean);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: cs.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: tt.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  baseline.scoreMean.toStringAsFixed(0),
                  style: tt.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: scoreColor,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  '/100',
                  style: tt.labelSmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (baseline.scoreMean / 100).clamp(0.0, 1.0),
                minHeight: 10,
                color: scoreColor,
                backgroundColor: cs.surfaceContainerHighest,
              ),
            ),
            const SizedBox(height: 12),
            _statRow(context,
                label: 'Hamowanie / km',
                value: baseline.brakingPerKmMean.toStringAsFixed(2),
                icon: Icons.do_not_touch),
            _statRow(context,
                label: 'Gwa\u0142t. przyspieszenia / km',
                value: baseline.rapidAccPerKmMean.toStringAsFixed(2),
                icon: Icons.speed),
            _statRow(context,
                label: 'Cykle hm.→przysp. / km',
                value: baseline.accDeccPerKmMean.toStringAsFixed(2),
                icon: Icons.visibility),
            _statRow(context,
                label: 'Czas poza RPM',
                value:
                    '${(baseline.overRPMShareMean * 100).toStringAsFixed(0)}%',
                icon: Icons.tune),
            _statRow(context,
                label: 'Bieg ja\u0142owy',
                value:
                    '${(baseline.idleShareMean * 100).toStringAsFixed(0)}%',
                icon: Icons.sports_score),
            if (baseline.fuelMean > 0)
              _statRow(context,
                  label: '\u015arednio spalania',
                  value:
                      '${baseline.fuelMean.toStringAsFixed(1)} l/100km',
                  icon: Icons.local_gas_station),
          ],
        ),
      ),
    );
  }
}

// ── Sparkline card (recent scores) ───────────────────────────────────────

class _SparklineCard extends StatelessWidget {
  const _SparklineCard({required this.scores});

  final List<double> scores;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.show_chart, size: 20, color: cs.secondary),
                const SizedBox(width: 8),
                Text(
                  'Ostatnie przejazdy',
                  style:
                      tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 80,
              child: _ScoreBarChart(scores: scores),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScoreBarChart extends StatelessWidget {
  const _ScoreBarChart({required this.scores});

  final List<double> scores;

  Color _colorFor(BuildContext context, double v) {
    final cs = Theme.of(context).colorScheme;
    if (v < 40) return cs.error;
    if (v < 70) return cs.tertiary;
    return cs.primary;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: scores.asMap().entries.map((e) {
        final score = e.value.clamp(0.0, 100.0);
        final color = _colorFor(context, score);
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  score.toStringAsFixed(0),
                  style: tt.labelSmall?.copyWith(
                    fontSize: 9,
                    color: cs.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    height: (score / 100) * 60,
                    child: ColoredBox(color: color),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ── Weak areas card ────────────────────────────────────────────────────────

class _WeakAreasCard extends StatelessWidget {
  const _WeakAreasCard({required this.areas});

  final List<String> areas;

  IconData _iconForArea(String area) {
    switch (area) {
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

  String _labelForArea(String area) {
    switch (area) {
      case 'braking':
        return 'Hamowanie — unikaj gwa\u0142townych hamowań. Utrzymuj bezpieczny odst\u0119p.';
      case 'acceleration':
        return 'Przyspieszanie — p\u0142ynnie zwi\u0119kszaj pr\u0119dko\u015b\u0107. Unikaj szarpni\u0119\u0107.';
      case 'rpm':
        return 'Obroty silnika — zmieniaj biegi w optymalnym zakresie (1500–2500 rpm).';
      case 'idle':
        return 'Bieg ja\u0142owy — ogranicz postoje z w\u0142\u0105czonym silnikiem.';
      case 'speed':
        return 'Sta\u0142o\u015b\u0107 pr\u0119dko\u015bci — utrzymuj sta\u0142\u0105 pr\u0119dko\u015b\u0107, zw\u0142aszcza na trasie.';
      case 'anticipation':
        return 'Antycypacja — przewiduj sytuacj\u0119 na drodze. Unikaj ci\u0105g\u0142ych cykli hamowania i przyspieszania.';
      default:
        return area;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.tips_and_updates, size: 20, color: cs.tertiary),
                const SizedBox(width: 8),
                Text(
                  'Obszary do poprawy',
                  style:
                      tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...areas.map(
              (area) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: cs.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        _iconForArea(area),
                        size: 16,
                        color: cs.onErrorContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _labelForArea(area),
                        style: tt.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
