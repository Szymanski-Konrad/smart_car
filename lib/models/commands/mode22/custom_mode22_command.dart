import 'package:flutter/material.dart';
import 'package:smart_car_old/models/commands/mode22/mode22_obd_command.dart';

/// Generic Mode 22 command for user-configured manufacturer PIDs.
///
/// The user provides a 6-char PID (e.g. `'22F441'`), a human-readable name,
/// and optionally a scale factor + offset so the raw 2-byte value maps to the
/// expected engineering unit.
///
/// Formula: `result = (A * 256 + B) * scale + offset`
class CustomMode22Command extends Mode22ObdCommand {
  CustomMode22Command({
    required String pid,
    required this.label,
    required this.unitLabel,
    this.scale = 1.0,
    this.offset = 0.0,
    double min = 0,
    double max = 65535,
    int prio = 1,
  }) : super(pid, min: min, max: max, prio: prio);

  final String label;
  final String unitLabel;
  final double scale;
  final double offset;

  @override
  String get name => label;

  @override
  String get description => 'Custom Mode 22 PID: $command';

  @override
  String get unit => unitLabel;

  @override
  String get formattedResult => result.isFinite
      ? '${result.toStringAsFixed(2)} $unit'
      : super.formattedResult;

  @override
  void performCalculations(List<int> data) {
    if (data.length >= 2) {
      result = (data[0] * 256 + data[1]) * scale + offset;
      super.performCalculations(data);
    } else if (data.length == 1) {
      result = data[0] * scale + offset;
      super.performCalculations(data);
    }
  }

  @override
  Color get color => normalColor;

  @override
  IconData get icon => Icons.tune;
}
