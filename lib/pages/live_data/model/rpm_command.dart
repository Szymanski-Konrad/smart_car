import 'package:flutter/material.dart';
import 'package:smart_car_old/pages/live_data/model/abstract_commands/visible_obd_command.dart';

class RpmCommand extends VisibleObdCommand {
  RpmCommand()
      : super('010C', min: 0, max: 7000, prio: 0, enableHistory: false);

  @override
  Color get color {
    if (max * 0.9 < result) return dangerColor;
    if (max * 0.8 < result) return warningColor;
    return normalColor;
  }

  @override
  String get description => 'Engine rotation speed';

  @override
  String get name => 'RPM';

  @override
  void performCalculations(List<int> data) {
    if (data.length >= 2) {
      result = (256 * data[0] + data[1]) / 4;
      super.performCalculations(data);
    }
  }

  @override
  String get unit => 'rpm';

  @override
  IconData get icon => Icons.speed;

  @override
  String get formattedResult =>
      result.isFinite ? '${result.toInt()}' : super.formattedResult;
}
