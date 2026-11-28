/// Znak (lub znaki) kończące komendę wysyłaną do ELM327.
///
/// Większość adapterów wymaga samego CR (`\r`), część klonów akceptuje
/// tylko CRLF (`\r\n`). Opcja pozwala przetestować oba warianty na jednym
/// samochodzie bez rekompilowania aplikacji.
enum ObdLineEnding {
  cr,
  crLf,
}

extension ObdLineEndingExtension on ObdLineEnding {
  /// Exact bytes appended to every command sent to the adapter.
  String get value => this == ObdLineEnding.cr ? '\r' : '\r\n';

  String get label => this == ObdLineEnding.cr ? r'CR (\r)' : r'CR+LF (\r\n)';

  String get description {
    switch (this) {
      case ObdLineEnding.cr:
        return 'Zalecane przez ELM327 — jeden znak powrotu karetki.';
      case ObdLineEnding.crLf:
        return 'Poprzednie zachowanie aplikacji — komenda +\r\n.';
    }
  }
}

/// Most between persisted [Settings] and [BTConnection].
///
/// Kept intentionally tiny: the settings model is freezed and available only
/// through the cubit, while the Bluetooth layer intentionally imports no blocs.
class ObdLineEndingSettings {
  ObdLineEndingSettings._();

  /// Updated by [SettingsCubit.loadSettings] and `updateObdLineEnding`.
  /// Defaults to the legacy value so behaviour is unchanged before settings load.
  static ObdLineEnding current = ObdLineEnding.crLf;
}
