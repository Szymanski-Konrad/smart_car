import 'package:smart_car_old/pages/live_data/model/abstract_commands/percent_obd_command.dart';

class CommandedThrottleActuatorCommand extends PercentObdCommand {
  CommandedThrottleActuatorCommand() : super('014C', prio: 1);

  @override
  String get description => 'Commanded throttle actuator';

  @override
  String get name => 'Actuator';
}
