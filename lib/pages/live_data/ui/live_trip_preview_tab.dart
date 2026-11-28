import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_car_old/app/blocs/global_bloc.dart';
import 'package:smart_car_old/app/resources/pids.dart';
import 'package:smart_car_old/features/trip_analysis/driving_style_scorer.dart';
import 'package:smart_car_old/models/commands/transmission_actual_gear_command.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_cubit.dart';
import 'package:smart_car_old/pages/live_data/bloc/live_data_state.dart';
import 'package:smart_car_old/pages/live_data/model/abstract_commands/visible_obd_command.dart';
import 'package:smart_car_old/pages/live_data/model/trip_record.dart';

// ─── Dashboard grid config ────────────────────────────────────────────────────

class DashConfig {
  DashConfig({this.rows = 2, this.cols = 2});

  final int rows; // 1-4
  final int cols; // 1-3

  static const _kRows = 'dash_rows';
  static const _kCols = 'dash_cols';

  DashConfig copyWith({int? rows, int? cols}) =>
      DashConfig(rows: rows ?? this.rows, cols: cols ?? this.cols);

  static Future<DashConfig> load() async {
    final prefs = await SharedPreferences.getInstance();
    return DashConfig(
      rows: (prefs.getInt(_kRows) ?? 2).clamp(1, 4),
      cols: (prefs.getInt(_kCols) ?? 2).clamp(1, 3),
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kRows, rows);
    await prefs.setInt(_kCols, cols);
  }
}

// ─── Main widget ─────────────────────────────────────────────────────────────

class LiveTripPreviewTab extends StatefulWidget {
  const LiveTripPreviewTab({super.key});

  @override
  State<LiveTripPreviewTab> createState() => _LiveTripPreviewTabState();
}

class _LiveTripPreviewTabState extends State<LiveTripPreviewTab> {
  DashConfig _config = DashConfig();
  bool _configLoaded = false;

  @override
  void initState() {
    super.initState();
    DashConfig.load().then((c) {
      if (mounted) {
        setState(() {
          _config = c;
          _configLoaded = true;
        });
      }
    });
  }

  void _openConfigSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => _GridConfigSheet(
        config: _config,
        onChanged: (c) {
          setState(() => _config = c);
          c.save();
        },
      ),
    );
  }

  /// Exposed so LiveDataPage AppBar can call it.
  @override
  Widget build(BuildContext context) {
    if (!_configLoaded) return const SizedBox.shrink();
    return BlocBuilder<LiveDataCubit, LiveDataState>(
      bloc: GlobalBlocs.liveData,
      builder: (context, state) {
        final m = _Metrics.from(GlobalBlocs.liveData, state);
        return SafeArea(
          child: _GridDashboard(
            m: m,
            config: _config,
            onGridConfig: _openConfigSheet,
          ),
        );
      },
    );
  }
}

// ─── Data container ──────────────────────────────────────────────────────────

class _Metrics {
  const _Metrics({
    required this.state,
    required this.trip,
    this.speed,
    this.avgSpeed,
    this.rpm,
    this.fuelPct,
    this.coolant,
    this.coolantUnit = '°C',
    this.gear,
    this.loadPct,
  });

  factory _Metrics.from(LiveDataCubit cubit, LiveDataState state) {
    VisibleObdCommand? pid(String hex) {
      final full = '01$hex';
      for (final c in cubit.commands) {
        if (c is VisibleObdCommand && c.command == full) return c;
      }
      return null;
    }

    double? num(VisibleObdCommand? c) {
      if (c == null) return null;
      final v = c.result.toDouble();
      return v.isFinite ? v : null;
    }

    final trip = state.tripRecord;
    final coolantCmd =
        pid(Pids.engineCoolant) ?? pid(Pids.engineCoolantTempExtended);

    TransmissionActualGearCommand? gearCmd;
    for (final c in cubit.commands) {
      if (c is TransmissionActualGearCommand) {
        gearCmd = c;
        break;
      }
    }

    return _Metrics(
      state: state,
      trip: trip,
      speed:
          num(pid(Pids.speed)) ??
          (trip.currentSpeed >= 0 ? trip.currentSpeed.toDouble() : null),
      avgSpeed: trip.averageSpeed.isFinite && trip.averageSpeed >= 0
          ? trip.averageSpeed
          : null,
      rpm: cubit.replayRpm ?? num(pid(Pids.rpm)),
      fuelPct:
          num(pid(Pids.fuelLevel)) ??
          (trip.currentFuelLvl.isFinite && trip.currentFuelLvl >= 0
              ? trip.currentFuelLvl
              : null),
      coolant: num(coolantCmd),
      coolantUnit: coolantCmd?.unit ?? '°C',
      gear: gearCmd?.formattedResult,
      loadPct: num(pid(Pids.engineLoad)),
    );
  }

  final LiveDataState state;
  final TripRecord trip;
  final double? speed;
  final double? avgSpeed;
  final double? rpm;
  final double? fuelPct;
  final double? coolant;
  final String coolantUnit;
  final String? gear;
  final double? loadPct;

  DrivingStyleScore? get styleScore => state.drivingStyleScore;

  double get instFuel {
    final v = trip.instFuelConsumption;
    return v.isFinite && v >= 0 ? v : -1.0;
  }

  double get avgFuel {
    final v = trip.avgFuelConsumption;
    return v.isFinite && v > 0 ? v : -1.0;
  }

  double get totalFuelUsed => trip.totalFuelUsed;

  String get distanceStr => '${trip.distance.toStringAsFixed(1)} km';

  String get timeStr {
    final sec = trip.totalTripSeconds;
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
    if (m > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
    return '${s}s';
  }

  String get fuelSource => state.fuelConsumptionSource.label;

  /// Estimated range in km; -1 when unavailable.
  double get range {
    final t = trip;
    if (t.tankSize == 0 || t.currentFuelLvl < 0) return -1;
    final avg = t.avgFuelConsumption;
    if (avg <= 0) return -1;
    return (t.tankSize * t.currentFuelLvl) / avg;
  }

  /// Format seconds as "Xh XXm", "Xm XXs" or "Xs".
  static String fmtSec(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) return '${h}h ${m.toString().padLeft(2, '0')}m';
    if (m > 0) return '${m}m ${s.toString().padLeft(2, '0')}s';
    return '${s}s';
  }
}

// ─── Tile ids ─────────────────────────────────────────────────────────────────

enum _TileId {
  speed,
  rpm,
  fuelComparison,
  fuelLevel,
  fuelDetails,
  timings,
  drivingEvents,
  sensors,
  style,
  gear,
  load,
}

// ─── Tile slot: which tile, how many cols it spans ────────────────────────────

class _TileSlot {
  const _TileSlot(this.id, {this.colSpan = 1, this.rowSpan = 1});
  final _TileId id;
  final int colSpan;
  final int rowSpan;
}

// ─── Unified grid dashboard ───────────────────────────────────────────────────

class _GridDashboard extends StatefulWidget {
  const _GridDashboard({
    required this.m,
    required this.config,
    required this.onGridConfig,
  });

  final _Metrics m;
  final DashConfig config;
  final VoidCallback onGridConfig;

  @override
  State<_GridDashboard> createState() => _GridDashboardState();
}

class _GridDashboardState extends State<_GridDashboard> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void didUpdateWidget(_GridDashboard old) {
    super.didUpdateWidget(old);
    if (old.config.rows != widget.config.rows ||
        old.config.cols != widget.config.cols) {
      // Reset to first page if layout changed
      if (_pageController.hasClients) {
        _pageController.jumpToPage(0);
        _currentPage = 0;
      }
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  /// Build the ordered list of tile slots, skipping unavailable optional tiles.
  List<_TileSlot> _buildSlots(_Metrics m, int cols) {
    final showSensors =
        m.coolant != null ||
        m.state.isTemperatureAvaliable ||
        m.state.isBarometerAvaliable ||
        m.state.gForce > 0.05 ||
        m.state.locationHeight > 0;

    return [
      _TileSlot(_TileId.speed),
      _TileSlot(_TileId.rpm),
      _TileSlot(_TileId.fuelComparison, colSpan: cols >= 3 ? 2 : 1),
      _TileSlot(_TileId.fuelLevel),
      _TileSlot(_TileId.fuelDetails, colSpan: cols),
      _TileSlot(_TileId.timings, colSpan: cols >= 2 ? 2 : 1),
      _TileSlot(_TileId.drivingEvents, colSpan: cols >= 2 ? 2 : 1),
      if (m.gear != null) _TileSlot(_TileId.gear),
      if (m.loadPct != null) _TileSlot(_TileId.load),
      if (showSensors) _TileSlot(_TileId.sensors, colSpan: cols),
      _TileSlot(_TileId.style, colSpan: cols),
    ];
  }

  /// Pack slots into pages of [rows]×[cols] cells.
  /// Each slot occupies colSpan×rowSpan cells on the current page.
  List<List<_TileSlot>> _packPages(List<_TileSlot> slots, int rows, int cols) {
    final pages = <List<_TileSlot>>[];
    var page = <_TileSlot>[];
    // Grid tracking: list of [row][col] occupation flags
    // Simple greedy: track how many cells remain on current row
    var usedCells = 0;
    final capacity = rows * cols;

    for (final slot in slots) {
      final needed = (slot.colSpan.clamp(1, cols)) * slot.rowSpan;
      if (usedCells + needed > capacity && page.isNotEmpty) {
        pages.add(page);
        page = [];
        usedCells = 0;
      }
      page.add(
        _TileSlot(
          slot.id,
          colSpan: slot.colSpan.clamp(1, cols),
          rowSpan: slot.rowSpan,
        ),
      );
      usedCells += needed;
    }
    if (page.isNotEmpty) pages.add(page);
    return pages;
  }

  Widget _buildTile(_TileId id, _Metrics m, BoxConstraints cell) {
    switch (id) {
      case _TileId.speed:
        return _SpeedTile(m: m);
      case _TileId.rpm:
        return _RpmTile(rpm: m.rpm);
      case _TileId.fuelComparison:
        return _FuelComparisonTile(inst: m.instFuel, avg: m.avgFuel);
      case _TileId.fuelLevel:
        return _FuelLevelTile(
          fuelPct: m.fuelPct,
          totalUsed: m.totalFuelUsed,
          accentColor: _fuelAlertColor(context, m.fuelPct),
        );
      case _TileId.fuelDetails:
        return _FuelDetailsTile(m: m);
      case _TileId.timings:
        return _TimingsTile(m: m);
      case _TileId.drivingEvents:
        return _DrivingEventsTile(m: m);
      case _TileId.sensors:
        return _SensorsTile(m: m);
      case _TileId.style:
        return _StyleTile(score: m.styleScore);
      case _TileId.gear:
        return _DataTile(
          label: 'Bieg',
          value: m.gear ?? '--',
          unit: '',
          icon: Icons.settings_outlined,
        );
      case _TileId.load:
        return _LoadTile(loadPct: m.loadPct ?? 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    final cfg = widget.config;
    final rows = cfg.rows;
    final cols = cfg.cols;
    final slots = _buildSlots(m, cols);
    final pages = _packPages(slots, rows, cols);
    final pageCount = pages.length;

    return Column(
      children: [
        // Grid config hint button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              InkWell(
                onTap: widget.onGridConfig,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.grid_view, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '$rows×$cols',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              const gap = 8.0;
              const hPad = 12.0;
              const vPad = 4.0;
              final totalW = constraints.maxWidth - hPad * 2 - gap * (cols - 1);
              final totalH =
                  constraints.maxHeight - vPad * 2 - gap * (rows - 1);
              final cellW = totalW / cols;
              final cellH = totalH / rows;
              final cellConstraints = BoxConstraints(
                maxWidth: cellW,
                maxHeight: cellH,
              );

              return PageView.builder(
                controller: _pageController,
                itemCount: pageCount,
                onPageChanged: (i) => setState(() => _currentPage = i),
                itemBuilder: (context, pageIdx) {
                  final pageSlots = pages[pageIdx];
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: hPad,
                      vertical: vPad,
                    ),
                    child: _GridPage(
                      slots: pageSlots,
                      cols: cols,
                      cellW: cellW,
                      cellH: cellH,
                      gap: gap,
                      metrics: m,
                      cellConstraints: cellConstraints,
                      buildTile: _buildTile,
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (pageCount > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                pageCount,
                (i) => _PageDot(active: i == _currentPage),
              ),
            ),
          ),
      ],
    );
  }
}

// ─── Grid page layout ─────────────────────────────────────────────────────────

class _GridPage extends StatelessWidget {
  const _GridPage({
    required this.slots,
    required this.cols,
    required this.cellW,
    required this.cellH,
    required this.gap,
    required this.metrics,
    required this.cellConstraints,
    required this.buildTile,
  });

  final List<_TileSlot> slots;
  final int cols;
  final double cellW;
  final double cellH;
  final double gap;
  final _Metrics metrics;
  final BoxConstraints cellConstraints;
  final Widget Function(_TileId, _Metrics, BoxConstraints) buildTile;

  @override
  Widget build(BuildContext context) {
    // Build rows by packing slots left-to-right
    final rows = <List<_TileSlot>>[];
    final currentRow = <_TileSlot>[];
    var rowCols = 0;
    for (final slot in slots) {
      final span = slot.colSpan.clamp(1, cols);
      if (rowCols + span > cols && currentRow.isNotEmpty) {
        rows.add(List.from(currentRow));
        currentRow.clear();
        rowCols = 0;
      }
      currentRow.add(_TileSlot(slot.id, colSpan: span));
      rowCols += span;
      if (rowCols >= cols) {
        rows.add(List.from(currentRow));
        currentRow.clear();
        rowCols = 0;
      }
    }
    if (currentRow.isNotEmpty) rows.add(currentRow);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int ri = 0; ri < rows.length; ri++) ...[
          if (ri > 0) SizedBox(height: gap),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (int ci = 0; ci < rows[ri].length; ci++) ...[
                  if (ci > 0) SizedBox(width: gap),
                  Builder(
                    builder: (ctx) {
                      final slot = rows[ri][ci];
                      final span = slot.colSpan.clamp(1, cols);
                      final tileW = cellW * span + gap * (span - 1);
                      final tileConstraints = BoxConstraints(
                        maxWidth: tileW,
                        maxHeight: cellH,
                      );
                      return SizedBox(
                        width: tileW,
                        child: buildTile(slot.id, metrics, tileConstraints),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ─── Grid config bottom sheet ─────────────────────────────────────────────────

class _GridConfigSheet extends StatefulWidget {
  const _GridConfigSheet({required this.config, required this.onChanged});

  final DashConfig config;
  final ValueChanged<DashConfig> onChanged;

  @override
  State<_GridConfigSheet> createState() => _GridConfigSheetState();
}

class _GridConfigSheetState extends State<_GridConfigSheet> {
  late int _rows;
  late int _cols;

  @override
  void initState() {
    super.initState();
    _rows = widget.config.rows;
    _cols = widget.config.cols;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Siatka dashboardu',
              style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            // Rows picker
            Text('Wiersze ($_rows)', style: tt.labelLarge),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int r = 1; r <= 4; r++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _GridChip(
                      label: '$r',
                      selected: _rows == r,
                      onTap: () {
                        setState(() => _rows = r);
                        widget.onChanged(DashConfig(rows: _rows, cols: _cols));
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            // Cols picker
            Text('Kolumny ($_cols)', style: tt.labelLarge),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int c = 1; c <= 3; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: _GridChip(
                      label: '$c',
                      selected: _cols == c,
                      onTap: () {
                        setState(() => _cols = c);
                        widget.onChanged(DashConfig(rows: _rows, cols: _cols));
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            // Preview
            _GridPreview(rows: _rows, cols: _cols, color: cs.primary),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _GridChip extends StatelessWidget {
  const _GridChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 52,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? cs.primary : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: selected ? cs.onPrimary : cs.onSurface,
          ),
        ),
      ),
    );
  }
}

class _GridPreview extends StatelessWidget {
  const _GridPreview({
    required this.rows,
    required this.cols,
    required this.color,
  });

  final int rows;
  final int cols;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        height: 80,
        width: 160,
        child: Column(
          children: [
            for (int r = 0; r < rows; r++) ...[
              if (r > 0) const SizedBox(height: 3),
              Expanded(
                child: Row(
                  children: [
                    for (int c = 0; c < cols; c++) ...[
                      if (c > 0) const SizedBox(width: 3),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: color.withAlpha(60),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: color.withAlpha(120)),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Alert color helpers ──────────────────────────────────────────────────────

Color? _fuelAlertColor(BuildContext context, double? pct) {
  if (pct == null) return null;
  final cs = Theme.of(context).colorScheme;
  if (pct < 15) return cs.error;
  if (pct < 25) return cs.tertiary;
  return null;
}

Color? _coolantAlertColor(BuildContext context, double? t) {
  if (t == null) return null;
  final cs = Theme.of(context).colorScheme;
  if (t >= 110) return cs.error;
  if (t >= 100) return cs.tertiary;
  return null;
}

// ─── Speed tile ───────────────────────────────────────────────────────────────

class _SpeedTile extends StatelessWidget {
  const _SpeedTile({required this.m});

  final _Metrics m;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final speedStr = m.speed == null ? '--' : m.speed!.toStringAsFixed(0);

    return _Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              speedStr,
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w900,
                height: 1,
                letterSpacing: -2,
                color: cs.onSurface,
              ),
            ),
          ),
          Text(
            'km/h',
            style: tt.titleSmall?.copyWith(
              color: cs.onSurfaceVariant,
              letterSpacing: 2,
            ),
          ),
          if (m.avgSpeed != null) ...[
            const SizedBox(height: 4),
            Text(
              'śr. ${m.avgSpeed!.toStringAsFixed(0)} km/h',
              style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── RPM tile ────────────────────────────────────────────────────────────────

class _RpmTile extends StatelessWidget {
  const _RpmTile({required this.rpm});

  final double? rpm;

  static const _maxRpm = 7000.0;
  static const _warnRpm = 4500.0;
  static const _redRpm = 5500.0;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final progress = rpm == null ? 0.0 : (rpm! / _maxRpm).clamp(0.0, 1.0);
    final isRed = rpm != null && rpm! > _redRpm;
    final isWarn = rpm != null && rpm! > _warnRpm;
    final barColor = isRed
        ? cs.error
        : isWarn
        ? cs.tertiary
        : cs.secondary;

    return _Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.tune, size: 14, color: cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    'RPM',
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              Text(
                rpm == null ? '--' : rpm!.toStringAsFixed(0),
                style: tt.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isRed ? cs.error : cs.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 14,
              color: rpm == null ? cs.surfaceContainerHighest : barColor,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '0',
                style: tt.labelSmall?.copyWith(color: cs.outlineVariant),
              ),
              Text(
                '7000',
                style: tt.labelSmall?.copyWith(color: cs.outlineVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Generic data tile ────────────────────────────────────────────────────────

class _DataTile extends StatelessWidget {
  const _DataTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
  });

  final String label;
  final String value;
  final String unit;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return _Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: tt.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                      height: 1,
                    ),
                  ),
                  if (unit.isNotEmpty)
                    TextSpan(
                      text: ' $unit',
                      style: tt.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Fuel comparison tile ────────────────────────────────────────────────────

class _FuelComparisonTile extends StatelessWidget {
  const _FuelComparisonTile({required this.inst, required this.avg});

  final double inst; // -1 if unavailable
  final double avg; // -1 if unavailable

  static const _scale = 25.0; // max l/100 for bar

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    final hasInst = inst >= 0;
    final hasAvg = avg > 0;

    final instFrac = hasInst ? (inst / _scale).clamp(0.0, 1.0) : 0.0;
    final avgFrac = hasAvg ? (avg / _scale).clamp(0.0, 1.0) : 0.0;

    Color instColor;
    if (!hasInst) {
      instColor = cs.surfaceContainerHighest;
    } else if (!hasAvg) {
      instColor = cs.secondary;
    } else if (inst <= avg * 0.95) {
      instColor = cs.primary; // saving fuel
    } else if (inst >= avg * 1.1) {
      instColor = cs.error; // burning more
    } else {
      instColor = cs.tertiary; // roughly same
    }

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_gas_station_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Spalanie',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              Text(
                'l/100',
                style: tt.labelMedium?.copyWith(color: cs.outlineVariant),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _FuelBar(
            label: 'Bieżące',
            value: hasInst ? inst : null,
            fraction: instFrac,
            barColor: instColor,
          ),
          const SizedBox(height: 7),
          _FuelBar(
            label: 'Średnie',
            value: hasAvg ? avg : null,
            fraction: avgFrac,
            barColor: cs.secondary,
          ),
        ],
      ),
    );
  }
}

class _FuelBar extends StatelessWidget {
  const _FuelBar({
    required this.label,
    required this.value,
    required this.fraction,
    required this.barColor,
  });

  final String label;
  final double? value;
  final double fraction;
  final Color barColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Row(
      children: [
        SizedBox(
          width: 62,
          child: Text(
            label,
            style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 14,
              color: value == null ? cs.surfaceContainerHighest : barColor,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 36,
          child: Text(
            value == null ? '--' : value!.toStringAsFixed(1),
            textAlign: TextAlign.right,
            style: tt.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: value == null ? cs.onSurfaceVariant : barColor,
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Fuel level tile ──────────────────────────────────────────────────────────

class _FuelLevelTile extends StatelessWidget {
  const _FuelLevelTile({
    required this.fuelPct,
    required this.totalUsed,
    this.accentColor,
  });

  final double? fuelPct;
  final double totalUsed;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = accentColor ?? cs.onSurface;
    final barColor = accentColor ?? cs.secondary;
    final pct = fuelPct ?? 0.0;

    return _Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.water_drop_outlined,
                size: 16,
                color: accentColor ?? cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Paliwo',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: fuelPct == null ? '--' : fuelPct!.toStringAsFixed(0),
                    style: tt.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                      height: 1,
                    ),
                  ),
                  TextSpan(
                    text: ' %',
                    style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: fuelPct == null ? 0.0 : (pct / 100).clamp(0.0, 1.0),
              minHeight: 10,
              color: fuelPct == null ? cs.surfaceContainerHighest : barColor,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          if (totalUsed > 0) ...[
            const SizedBox(height: 6),
            Text(
              '∑ ${totalUsed.toStringAsFixed(2)} L',
              style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Engine load tile ─────────────────────────────────────────────────────────

class _LoadTile extends StatelessWidget {
  const _LoadTile({required this.loadPct});

  final double loadPct;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final pct = loadPct.clamp(0.0, 100.0);
    final barColor = pct > 80
        ? cs.error
        : pct > 60
        ? cs.tertiary
        : cs.secondary;

    return _Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(Icons.auto_graph, size: 16, color: cs.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(
                    'Obciążenie',
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              Text(
                '${pct.toStringAsFixed(0)} %',
                style: tt.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: pct / 100,
              minHeight: 12,
              color: barColor,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Timings tile ─────────────────────────────────────────────────────────────

class _TimingsTile extends StatelessWidget {
  const _TimingsTile({required this.m});

  final _Metrics m;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final trip = m.trip;
    final total = trip.totalTripSeconds;
    final drive = trip.tripSeconds;
    final idle = trip.idleTripSeconds;
    final driveFrac = total > 0 ? (drive / total).clamp(0.0, 1.0) : 0.0;
    final routeTotal =
        trip.urbanSeconds + trip.suburbanSeconds + trip.highwaySeconds;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.timer_outlined, size: 16, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Czas jazdy',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              Text(
                m.timeStr,
                style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Drive / Idle split bar
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: driveFrac,
              minHeight: 12,
              color: cs.primary,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _DotLabel(
                color: cs.primary,
                label: 'Jazda',
                value: _Metrics.fmtSec(drive),
              ),
              const SizedBox(width: 16),
              _DotLabel(
                color: cs.surfaceContainerHighest,
                label: 'Postój',
                value: _Metrics.fmtSec(idle),
                isMuted: true,
              ),
              const Spacer(),
              if (trip.distance > 0)
                Text(
                  '${trip.distance.toStringAsFixed(1)} km',
                  style: tt.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
            ],
          ),
          // Route type breakdown
          if (routeTotal > 0) ...[
            const SizedBox(height: 10),
            _RouteTypeBar(trip: trip, routeTotal: routeTotal),
          ],
          // Over-RPM warning
          if (trip.overRPMDriveTime > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  Icons.warning_amber_outlined,
                  size: 14,
                  color: cs.tertiary,
                ),
                const SizedBox(width: 4),
                Text(
                  'Przekr. RPM: ${_Metrics.fmtSec(trip.overRPMDriveTime)}',
                  style: tt.labelMedium?.copyWith(color: cs.tertiary),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DotLabel extends StatelessWidget {
  const _DotLabel({
    required this.color,
    required this.label,
    required this.value,
    this.isMuted = false,
  });

  final Color color;
  final String label;
  final String value;
  final bool isMuted;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: tt.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
                height: 1.2,
              ),
            ),
            Text(
              value,
              style: tt.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: isMuted ? cs.onSurfaceVariant : cs.onSurface,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _RouteTypeBar extends StatelessWidget {
  const _RouteTypeBar({required this.trip, required this.routeTotal});

  final TripRecord trip;
  final int routeTotal;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final urbanPct = (trip.urbanSeconds / routeTotal * 100).round();
    final subPct = (trip.suburbanSeconds / routeTotal * 100).round();
    final highPct = (trip.highwaySeconds / routeTotal * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: SizedBox(
            height: 8,
            child: Row(
              children: [
                if (trip.urbanSeconds > 0)
                  Expanded(
                    flex: trip.urbanSeconds,
                    child: Container(color: cs.tertiary),
                  ),
                if (trip.suburbanSeconds > 0)
                  Expanded(
                    flex: trip.suburbanSeconds,
                    child: Container(color: cs.secondary),
                  ),
                if (trip.highwaySeconds > 0)
                  Expanded(
                    flex: trip.highwaySeconds,
                    child: Container(color: cs.primary),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            if (trip.urbanSeconds > 0) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: cs.tertiary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                'Miasto $urbanPct%',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(width: 10),
            ],
            if (trip.suburbanSeconds > 0) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: cs.secondary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                'Podmiejskie $subPct%',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(width: 10),
            ],
            if (trip.highwaySeconds > 0) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                'Trasa $highPct%',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

// ─── Fuel details tile ────────────────────────────────────────────────────────

class _FuelDetailsTile extends StatelessWidget {
  const _FuelDetailsTile({required this.m});

  final _Metrics m;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final trip = m.trip;
    final rangeKm = m.range;
    final costs = trip.fuelCosts;
    final saved = trip.savedFuel;
    final perH = trip.totalTripSeconds > 0 && trip.totalFuelUsed > 0
        ? trip.avgFuelPerH
        : -1.0;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.local_gas_station,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Szczegóły paliwa',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              if (m.fuelSource.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    m.fuelSource,
                    style: tt.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _InfoCell(
                    icon: Icons.route_outlined,
                    label: 'Zasięg',
                    value: rangeKm < 0 ? '--' : rangeKm.toStringAsFixed(0),
                    unit: 'km',
                  ),
                ),
                VerticalDivider(thickness: 0.5, color: cs.outlineVariant),
                Expanded(
                  child: _InfoCell(
                    icon: Icons.payments_outlined,
                    label: 'Koszt',
                    value: costs > 0 ? costs.toStringAsFixed(2) : '--',
                    unit: 'zł',
                  ),
                ),
                VerticalDivider(thickness: 0.5, color: cs.outlineVariant),
                Expanded(
                  child: _InfoCell(
                    icon: Icons.eco_outlined,
                    label: 'Zaoszczędzono',
                    value: saved > 0 ? saved.toStringAsFixed(2) : '--',
                    unit: 'L',
                  ),
                ),
                VerticalDivider(thickness: 0.5, color: cs.outlineVariant),
                Expanded(
                  child: _InfoCell(
                    icon: Icons.speed_outlined,
                    label: 'Śr./h',
                    value: perH > 0 ? perH.toStringAsFixed(1) : '--',
                    unit: 'L/h',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCell extends StatelessWidget {
  const _InfoCell({
    required this.icon,
    required this.label,
    required this.value,
    required this.unit,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: cs.onSurfaceVariant),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: tt.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1,
              ),
            ),
          ),
          Text(
            unit,
            style: tt.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: tt.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontSize: 11,
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

// ─── Driving events tile ──────────────────────────────────────────────────────

class _DrivingEventsTile extends StatelessWidget {
  const _DrivingEventsTile({required this.m});

  final _Metrics m;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final trip = m.trip;

    final items = [
      _EventItem(
        icon: Icons.keyboard_arrow_up_rounded,
        label: 'Nagłe przysp.',
        value: trip.rapidAccelerations,
        warn: trip.rapidAccelerations >= 3,
      ),
      _EventItem(
        icon: Icons.keyboard_arrow_down_rounded,
        label: 'Gwałt. hamow.',
        value: trip.rapidBreakings,
        warn: trip.rapidBreakings >= 3,
        sub: trip.brakingHard > 0 ? 'silne: ${trip.brakingHard}' : null,
      ),
      _EventItem(
        icon: Icons.vibration,
        label: 'Szarpnięcia',
        value: trip.jerkEvents,
        warn: trip.jerkEvents >= 5,
      ),
      _EventItem(
        icon: Icons.bolt,
        label: 'Wys. G-force',
        value: trip.highGforce,
        warn: trip.highGforce >= 3,
      ),
      _EventItem(
        icon: Icons.turn_right,
        label: 'Skręty',
        value: trip.leftTurns + trip.rightTurns,
        warn: false,
      ),
      _EventItem(
        icon: Icons.play_arrow_rounded,
        label: 'Ruszenia',
        value: trip.starts,
        warn: false,
      ),
    ];

    final nonZero = items.where((e) => e.value > 0).toList();

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Zdarzenia jazdy',
                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (nonZero.isEmpty)
            Center(
              child: Text(
                'Brak zdarzeń',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: nonZero.map((e) => _EventBadge(item: e)).toList(),
            ),
        ],
      ),
    );
  }
}

class _EventItem {
  const _EventItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.warn,
    this.sub,
  });

  final IconData icon;
  final String label;
  final int value;
  final bool warn;
  final String? sub;
}

class _EventBadge extends StatelessWidget {
  const _EventBadge({required this.item});

  final _EventItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = item.warn ? cs.error : cs.onSurfaceVariant;
    final bgColor = item.warn ? cs.errorContainer : cs.surfaceContainerHighest;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(item.icon, size: 16, color: color),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.label,
                style: tt.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.2,
                ),
              ),
              Text(
                item.value.toString(),
                style: tt.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: color,
                  height: 1.2,
                ),
              ),
              if (item.sub != null)
                Text(
                  item.sub!,
                  style: tt.labelSmall?.copyWith(
                    color: color,
                    fontSize: 10,
                    height: 1.1,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Sensors tile ─────────────────────────────────────────────────────────────

class _SensorsTile extends StatelessWidget {
  const _SensorsTile({required this.m});

  final _Metrics m;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final s = m.state;
    final gForce = s.gForce;
    final gBarColor = gForce > 0.8
        ? cs.error
        : gForce > 0.4
        ? cs.tertiary
        : cs.secondary;

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.sensors, size: 16, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Czujniki',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              if (s.isTurning) _StatusBadge(label: 'Skręt', color: cs.tertiary),
              if (s.isHighGforce) ...[
                const SizedBox(width: 6),
                _StatusBadge(label: 'Wys. G', color: cs.error),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (m.coolant != null)
                _SensorCell(
                  icon: Icons.thermostat_outlined,
                  label: 'Ciecz',
                  value: '${m.coolant!.toStringAsFixed(0)} ${m.coolantUnit}',
                  accentColor: _coolantAlertColor(context, m.coolant),
                ),
              if (s.isTemperatureAvaliable)
                _SensorCell(
                  icon: Icons.device_thermostat,
                  label: 'Temp.',
                  value: '${s.temperature.toStringAsFixed(1)} °C',
                ),
              if (s.isBarometerAvaliable)
                _SensorCell(
                  icon: Icons.compress,
                  label: 'Ciśnienie',
                  value: '${s.barometer.toStringAsFixed(0)} hPa',
                ),
              if (s.locationHeight > 0)
                _SensorCell(
                  icon: Icons.terrain,
                  label: 'Wys. npm',
                  value: '${s.locationHeight.toStringAsFixed(0)} m',
                ),
              if (s.locationSlope.abs() > 0.5)
                _SensorCell(
                  icon: s.locationSlope > 0
                      ? Icons.trending_up
                      : Icons.trending_down,
                  label: 'Nachylenie',
                  value: '${s.locationSlope.toStringAsFixed(1)} %',
                  accentColor: s.locationSlope.abs() > 5 ? cs.tertiary : null,
                ),
            ],
          ),
          // G-Force bar
          if (gForce > 0.05) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 64,
                  child: Text(
                    'G-Force',
                    style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: (gForce / 1.5).clamp(0.0, 1.0),
                      minHeight: 12,
                      color: gBarColor,
                      backgroundColor: cs.surfaceContainerHighest,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 40,
                  child: Text(
                    gForce.toStringAsFixed(2),
                    textAlign: TextAlign.right,
                    style: tt.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: gBarColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: tt.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _SensorCell extends StatelessWidget {
  const _SensorCell({
    required this.icon,
    required this.label,
    required this.value,
    this.accentColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = accentColor ?? cs.onSurface;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: accentColor ?? cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: tt.labelSmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.2,
                ),
              ),
              Text(
                value,
                style: tt.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: color,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Driving style tile ───────────────────────────────────────────────────────

class _StyleTile extends StatelessWidget {
  const _StyleTile({required this.score});

  final DrivingStyleScore? score;

  Color _colorFor(BuildContext context, double v) {
    final cs = Theme.of(context).colorScheme;
    if (v < 40) return cs.error;
    if (v < 70) return cs.tertiary;
    return cs.primary;
  }

  Widget _bar(
    BuildContext context, {
    required String label,
    required double? value,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final color = value == null
        ? cs.onSurfaceVariant
        : _colorFor(context, value);
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: value == null ? 0.0 : (value / 100).clamp(0.0, 1.0),
              minHeight: 10,
              color: value == null ? cs.surfaceContainerHighest : color,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 32,
          child: Text(
            value == null ? '--' : value.toStringAsFixed(0),
            textAlign: TextAlign.right,
            style: tt.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final s = score;
    final overall = s?.overall;
    final overallColor = overall == null
        ? cs.onSurfaceVariant
        : _colorFor(context, overall);

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                Icons.drive_eta_outlined,
                size: 16,
                color: cs.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Styl jazdy',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              Text(
                overall == null ? '--' : overall.toStringAsFixed(0),
                style: tt.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: overallColor,
                ),
              ),
              Text(
                ' /100',
                style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _bar(context, label: 'Hamowanie', value: s?.brakingScore),
          const SizedBox(height: 5),
          _bar(context, label: 'Przyspiesz.', value: s?.accelerationScore),
          const SizedBox(height: 5),
          _bar(context, label: 'Antycypacja', value: s?.anticipationScore),
          const SizedBox(height: 5),
          _bar(context, label: 'Obroty', value: s?.rpmManagementScore),
          const SizedBox(height: 5),
          _bar(context, label: 'Prędkość', value: s?.speedConsistencyScore),
        ],
      ),
    );
  }
}

// ─── Shared card shell ────────────────────────────────────────────────────────

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(padding: const EdgeInsets.all(14), child: child),
    );
  }
}

// ─── Page indicator dot ───────────────────────────────────────────────────────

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
