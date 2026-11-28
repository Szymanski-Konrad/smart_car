import 'package:smart_car_old/pages/live_data/model/abstract_commands/visible_obd_command.dart';

/// Base class for SAE J2190 Mode 22 (manufacturer-specific) commands.
///
/// Request wire format : `22 XX YY \r\n`  (e.g. `22F441` for VAG boost)
/// Response wire format: `62 XX YY [data bytes]`
///
/// Subclasses must pass the full 6-char command string (e.g. `'22F441'`),
/// override [name], [description], [unit] and [performCalculations].
///
/// The cubit matches a `62`-prefixed response back to this command via
/// [mode22PidCode], which is the 4-char PID portion (`'F441'`).
abstract class Mode22ObdCommand extends VisibleObdCommand {
  Mode22ObdCommand(
    super.command, {
    required super.min,
    required super.max,
    required super.prio,
    super.enableHistory,
  }) : assert(
         command.length == 6 && command.toUpperCase().startsWith('22'),
         'Mode 22 command must be 6 chars starting with "22", got "$command"',
       );

  /// The 4-char manufacturer PID (bytes 1–2 of the response after the `62`
  /// service byte), used to route incoming `62XXYY…` responses.
  String get mode22PidCode => command.substring(2).toUpperCase();
}
