import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/resources/pids.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_cubit.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_state.dart';
import 'package:smart_car_old/pages/live_data/model/abstract_commands/visible_obd_command.dart';
import 'package:smart_car_old/pages/live_data/model/speed_command.dart';
import 'package:smart_car_old/pages/live_data/model/trip_record.dart';
import 'package:smart_car_old/pages/live_data/ui/charts/driving_heat_map.dart';

/// Zakładka z wykresami w czasie rzeczywistym
class ChartsTab extends StatefulWidget {
  const ChartsTab({super.key});

  @override
  State<ChartsTab> createState() => _ChartsTabState();
}

class _ChartsTabState extends State<ChartsTab> {
  // Historia punktów dla mapy ciepła
  final List<HeatMapPoint> _heatMapPoints = [];
  double? _lastSpeed;
  DateTime? _lastSpeedTime;
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LiveDataCubit, LiveDataState>(
      bloc: GlobalBlocs.liveData,
      builder: (context, state) {
        final cubit = GlobalBlocs.liveData;

        // Pobierz komendy
        final speedCmd = _getCommand<SpeedCommand>(cubit, Pids.speed);
        final rpmCmd = _getCommand(cubit, Pids.rpm);

        // Aktualizuj mapę ciepła
        _updateHeatMap(speedCmd, rpmCmd, state);

        return SafeArea(
          child: Column(
            children: [
              // Strony
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (i) => setState(() => _currentPage = i),
                  children: [
                    // Strona 1: Mapa ciepła
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildSectionHeader('Styl jazdy', Icons.speed),
                          const SizedBox(height: 8),
                          DrivingHeatMap(
                            points: _heatMapPoints,
                            rpmMin: 600,
                            rpmMax: 6000,
                            accMin: -8,
                            accMax: 8,
                            height: 220,
                          ),
                        ],
                      ),
                    ),
                    // Strona 2: Statystyki bieżącej podróży
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildSectionHeader('Bieżąca podróż', Icons.route),
                          const SizedBox(height: 8),
                          _buildCurrentTripStats(state),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Wskaźniki stron
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    2,
                    (i) => _PageDot(active: i == _currentPage),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  T? _getCommand<T extends VisibleObdCommand>(
    LiveDataCubit cubit,
    String pidHex,
  ) {
    final full = '01$pidHex';
    for (final c in cubit.commands) {
      if (c is T && c.command == full) return c;
    }
    // Fallback dla typów generycznych
    for (final c in cubit.commands) {
      if (c is VisibleObdCommand && c.command == full) return c as T?;
    }
    return null;
  }

  void _updateHeatMap(
    SpeedCommand? speedCmd,
    VisibleObdCommand? rpmCmd,
    LiveDataState state,
  ) {
    if (speedCmd == null || rpmCmd == null) return;

    final currentSpeed = speedCmd.result.toDouble();
    final currentRpm = rpmCmd.result.toDouble();
    final now = DateTime.now();

    // Oblicz przyspieszenie
    double acceleration = 0;
    if (_lastSpeed != null && _lastSpeedTime != null) {
      final timeDiff = now.difference(_lastSpeedTime!).inMilliseconds / 1000;
      if (timeDiff > 0 && timeDiff < 5) {
        acceleration = (currentSpeed - _lastSpeed!) / timeDiff; // km/h/s
      }
    }

    _lastSpeed = currentSpeed;
    _lastSpeedTime = now;

    // Zużycie paliwa
    final fuelConsumption = state.tripRecord.instFuelConsumption > 0
        ? state.tripRecord.instFuelConsumption
        : 0.0;

    // Dodaj punkt jeśli dane są sensowne
    if (currentRpm > 0 && currentSpeed >= 0 && fuelConsumption >= 0) {
      _heatMapPoints.add(
        HeatMapPoint(
          rpm: currentRpm,
          acceleration: acceleration,
          fuelConsumption: fuelConsumption,
        ),
      );

      // Ogranicz liczbę punktów
      if (_heatMapPoints.length > 500) {
        _heatMapPoints.removeAt(0);
      }
    }
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey[600]),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.grey[800],
          ),
        ),
      ],
    );
  }

  Widget _buildCurrentTripStats(LiveDataState state) {
    final trip = state.tripRecord;

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatItem(
                  icon: Icons.route,
                  label: 'Dystans',
                  value: '${trip.distance.toStringAsFixed(1)} km',
                  color: Colors.blue,
                ),
                _StatItem(
                  icon: Icons.timer,
                  label: 'Czas',
                  value: _formatDuration(
                    Duration(seconds: trip.totalTripSeconds),
                  ),
                  color: Colors.purple,
                ),
                _StatItem(
                  icon: Icons.speed,
                  label: 'Śr. prędkość',
                  value:
                      '${trip.averageSpeed.isFinite ? trip.averageSpeed.toStringAsFixed(0) : 0} km/h',
                  color: Colors.green,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _StatItem(
                  icon: Icons.local_gas_station,
                  label: 'Śr. spalanie',
                  value:
                      '${trip.avgFuelConsumption.isFinite && trip.avgFuelConsumption > 0 ? trip.avgFuelConsumption.toStringAsFixed(1) : '--'} l/100',
                  color: _getFuelColor(trip.avgFuelConsumption),
                ),
                _StatItem(
                  icon: Icons.water_drop,
                  label: 'Zużyte paliwo',
                  value: '${trip.totalFuelUsed.toStringAsFixed(2)} l',
                  color: Colors.orange,
                ),
                _StatItem(
                  icon: Icons.eco,
                  label: 'Oszczędzone',
                  value: '${trip.savedFuel.toStringAsFixed(2)} l',
                  color: Colors.green,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m}m';
    if (m > 0) return '${m}m ${s}s';
    return '${s}s';
  }

  Color _getFuelColor(double fuel) {
    if (!fuel.isFinite || fuel <= 0) return Colors.grey;
    if (fuel < 6) return Colors.green;
    if (fuel < 8) return Colors.lightGreen;
    if (fuel < 10) return Colors.yellow.shade700;
    if (fuel < 12) return Colors.orange;
    return Colors.red;
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: color, size: 24),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }
}

class _PageDot extends StatelessWidget {
  const _PageDot({required this.active});
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      width: active ? 12 : 8,
      height: active ? 12 : 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? color : color.withAlpha(77),
      ),
    );
  }
}
