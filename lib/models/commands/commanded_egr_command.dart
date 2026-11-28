import 'package:smart_car_old/pages/live_data/model/abstract_commands/percent_obd_command.dart';

class CommandedEGRCommand extends PercentObdCommand {
  CommandedEGRCommand() : super('012C', prio: 1);

  @override
  String get description => 'Commanded EGR';

  @override
  String get name => 'EGR';
}
