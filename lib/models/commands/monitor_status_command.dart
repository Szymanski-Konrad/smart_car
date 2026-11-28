import 'package:flutter/material.dart';
import 'package:smart_car_old/pages/live_data/model/abstract_commands/visible_obd_command.dart';

/// PID 0x01 - Monitor status since DTCs cleared
/// 4 bytes:
///   A: bit7 = MIL on/off, bits 6-0 = number of DTC confirmations
///   B-D: per-monitor test available/completed bitmask
class MonitorStatusCommand extends VisibleObdCommand {
  MonitorStatusCommand() : super('0101', min: 0, max: 127, prio: 1);

  bool milOn = false;
  int dtcCount = 0;
  bool isSparkIgnition = true;

  @override
  void performCalculations(List<int> data) {
    if (data.length >= 4) {
      milOn = (data[0] >> 7) & 1 == 1;
      dtcCount = data[0] & 0x7F;
      // bit6 of B: 0 = spark ignition, 1 = compression (diesel)
      isSparkIgnition = (data[1] >> 3) & 1 == 0;
      result = dtcCount.toDouble();
      super.performCalculations(data);
    }
  }

  @override
  String get formattedResult =>
      'MIL:${milOn ? 'ON' : 'off'} ${dtcCount}DTC';

  @override
  Color get color {
    if (milOn) return dangerColor;
    if (dtcCount > 0) return warningColor;
    return normalColor;
  }

  @override
  String get description => 'Monitor status since DTCs cleared (MIL + DTC count)';

  @override
  IconData get icon => Icons.warning_amber;

  @override
  String get name => 'MIL status';

  @override
  String get unit => '';
}
