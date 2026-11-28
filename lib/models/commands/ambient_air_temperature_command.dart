import 'package:smart_car_old/pages/live_data/model/abstract_commands/temp_obd_command.dart';

class AmbientAirTemperatureCommand extends TempObdCommand {
  AmbientAirTemperatureCommand() : super('0146', prio: 10);

  @override
  String get description => 'Ambient air temperature';

  @override
  String get name => 'Ambient temp';
}
