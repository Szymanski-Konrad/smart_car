import 'package:smart_car_old/pages/live_data/model/abstract_commands/percent_obd_command.dart';

class RelativeThrottlePositionCommand extends PercentObdCommand {
  RelativeThrottlePositionCommand() : super('0145', prio: 1);

  @override
  String get description => 'Relative Throttle Position';

  @override
  String get name => 'Rel. throttle';

  @override
  String get unit => '%';
}
