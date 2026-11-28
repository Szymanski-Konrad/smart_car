import 'package:smart_car_old/pages/live_data/model/abstract_commands/visible_obd_command.dart';

abstract class PercentObdCommand extends VisibleObdCommand {
  PercentObdCommand(super.command,
      {required super.prio,
      double super.min = 0,
      double super.max = 100,
      super.enableHistory});

  @override
  String get formattedResult =>
      result.isFinite ? '${result.toInt()} %' : super.formattedResult;

  @override
  String get unit => '%';

  @override
  void performCalculations(List<int> data) {
    if (data.isNotEmpty) {
      result = (100 * data[0]) / 255;
      super.performCalculations(data);
    }
  }
}
