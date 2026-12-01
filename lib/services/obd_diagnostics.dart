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

  /// Wysyła komendy tylko wtedy, gdy gniazdo Bluetooth jest faktycznie
  /// połączone. Pierwszy błąd wysyłki przerywa zestaw, aby nie zaśmiecać logów.
  Future<void> runSweep() async {
    final bt = BTConnection();
    if (!bt.isConnected) {
      throw StateError('Brak połączenia z urządzeniem OBD II');
    }

    for (final DiagnosticCommand command in DiagnosticCommands.all) {
      final sent = await bt.sendCommand(command.command);
      if (!sent) {
        throw StateError('Nie udało się wysłać komendy ${command.command}');
      }
      await Future<void>.delayed(commandDelay);
    }

    // Przywróć domyślny nagłówek broadcast (po ATSH 7E0 z komend UDS).
    final restored = await bt.sendCommand('ATSH 7DF');
    if (!restored) {
      throw StateError('Nie udało się przywrócić nagłówka ATSH 7DF');
    }
    await Future<void>.delayed(commandDelay);
  }
}
