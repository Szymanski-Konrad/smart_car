import 'package:smart_car_old/app/resources/diagnostic_commands.dart';
import 'package:smart_car_old/utils/bt_connection.dart';

/// Wysyła zestaw komend diagnostycznych, których odpowiedzi są zapisywane
/// przez [RawObdCapture] razem ze zwykłą komunikacją (hooki w BTConnection).
///
/// UWAGA: nie wysyłamy `04` (czyszczenie DTC) — tylko odczyt: 03, 07, 0A.
class ObdDiagnostics {
  ObdDiagnostics._();

  static final ObdDiagnostics instance = ObdDiagnostics._();

  /// Odstęp między komendami — ELM327 musi zdążyć odpowiedzieć (`>`).
  static const Duration commandDelay = Duration(milliseconds: 400);

  Future<void> runSweep() async {
    for (final DiagnosticCommand command in DiagnosticCommands.all) {
      BTConnection().sendCommand(command.command);
      await Future<void>.delayed(commandDelay);
    }
    // Przywróć domyślny nagłówek broadcast (po ATSH 7E0 z komend UDS).
    BTConnection().sendCommand('ATSH 7DF');
    await Future<void>.delayed(commandDelay);
  }
}
