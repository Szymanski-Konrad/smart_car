import 'package:flutter/material.dart';
import 'package:smart_car_old/models/commands/mode22/mode22_obd_command.dart';

/// Known Mode 22 PID presets for common OEM platforms.
///
/// Usage:
///   commands.add(BoostPressureMode22Command(preset: BoostPressurePreset.vag));
enum BoostPressurePreset {
  /// VAG (VW / Audi / Skoda / Seat) — PID `22F441`
  /// Formula: ((A * 256) + B) * 0.012166 → kPa absolute
  vag('22F441', 'VAG (VW/Audi/Skoda/Seat)'),

  /// BMW N-series — PID `222D42`
  /// Formula: ((A * 256) + B) * 0.01 → kPa gauge
  bmw('222D42', 'BMW'),

  /// Toyota / Lexus turbo — PID `21E007`
  /// Formula: ((A * 256) + B) * 0.006897 → kPa gauge
  toyota('2121E0', 'Toyota/Lexus');

  const BoostPressurePreset(this.pid, this.label);
  final String pid;
  final String label;
}

/// PID `22XXXX` — Boost / intake manifold pressure (manufacturer-specific).
///
/// Supports common OEM presets (VAG, BMW, Toyota) or a user-supplied PID.
///
/// By default assumes a 2-byte big-endian value in kPa. Override
/// [performCalculations] in a subclass for non-standard formulas.
class BoostPressureMode22Command extends Mode22ObdCommand {
  BoostPressureMode22Command({BoostPressurePreset? preset, String? customPid})
    : assert(
        preset != null || customPid != null,
        'Provide either a preset or a customPid string',
      ),
      _preset = preset,
      super(
        (preset?.pid ?? customPid)!,
        min: 0,
        max: 400,
        prio: 1,
        enableHistory: true,
      );

  final BoostPressurePreset? _preset;

  @override
  String get name => 'Boost pressure';

  @override
  String get description =>
      'Intake manifold / boost pressure${_preset != null ? ' (${_preset.label})' : ' (custom)'}';

  @override
  String get unit => 'kPa';

  @override
  IconData get icon => Icons.speed;

  @override
  String get formattedResult => result.isFinite
      ? '${result.toStringAsFixed(1)} $unit'
      : super.formattedResult;

  @override
  void performCalculations(List<int> data) {
    if (data.length >= 2) {
      // Default formula shared across most OEMs: big-endian 2-byte kPa
      result = (data[0] * 256 + data[1]) * 0.01;
      super.performCalculations(data);
    }
  }

  @override
  Color get color {
    // Atmospheric is ~101 kPa; meaningful boost starts ~120+
    if (result > 220) return dangerColor;
    if (result > 180) return warningColor;
    return normalColor;
  }
}
