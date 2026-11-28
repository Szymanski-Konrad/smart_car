/// Komendy przydatne do jednorazowego "snapshotu" diagnostycznego auta.
///
/// Zasady:
/// - nie wysyłamy `04` (czyści DTC i resetuje gotowość monitorów),
/// - `0902` zawiera VIN — plik z surową komunikacją jest domyślnie redagowany,
/// - bitmapy `01 00 ... 01 E0` pozwalają wykryć, które PID-y w ogóle istnieją,
///   żeby nie zapytać o nieobsługiwane.
enum DiagnosticCommandKind {
  adapter,
  supportedPids,
  liveData,
  dtc,
  vehicleInfo,
  extended,
}

class DiagnosticCommand {
  const DiagnosticCommand(
    this.command,
    this.label, {
    required this.kind,
    this.redact = false,
  });

  final String command;
  final String label;
  final DiagnosticCommandKind kind;

  /// Czy odpowiedź zawiera dane osobowe (VIN / numer seryjny ECU).
  final bool redact;

  @override
  String toString() => '$command — $label';
}

class DiagnosticCommands {
  const DiagnosticCommands._();

  /// Inicjalizacja adaptera — każda odpowiedź kończy się znakiem `>`.
  static const List<DiagnosticCommand> initialize = <DiagnosticCommand>[
    DiagnosticCommand('ATZ', 'Reset adaptera / wersja ELM327',
        kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATI', 'Wersja adaptera', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATRV', 'Napięcie akumulatora', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATDP', 'Aktualny protokół', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATE0', 'Echo wyłączone', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATS0', 'Spacje wyłączone', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATL0', 'Linefeed wyłączony', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATH0', 'Nagłówki CAN wyłączone', kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATAL', 'Długie komunikaty dozwolone',
        kind: DiagnosticCommandKind.adapter),
    DiagnosticCommand('ATSP0', 'Automatyczny wybór protokołu',
        kind: DiagnosticCommandKind.adapter),
  ];

  /// Łańcuch bitmap obsługiwanych PID-ów (STARDAT/ISO 15031-5).
  static const List<DiagnosticCommand> supportedPids = <DiagnosticCommand>[
    DiagnosticCommand('0100', 'Obsługiwane PID 01–20',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('0120', 'Obsługiwane PID 21–40',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('0140', 'Obsługiwane PID 41–60',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('0160', 'Obsługiwane PID 61–80',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('0180', 'Obsługiwane PID 81–A0',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('01A0', 'Obsługiwane PID A1–C0',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('01C0', 'Obsługiwane PID C1–E0',
        kind: DiagnosticCommandKind.supportedPids),
    DiagnosticCommand('01E0', 'Obsługiwane PID E1–FF',
        kind: DiagnosticCommandKind.supportedPids),
  ];

  /// Kluczowe wartości do analizy jazdy i spalania.
  static const List<DiagnosticCommand> liveData = <DiagnosticCommand>[
    DiagnosticCommand('0101', 'Status MIL i liczba DTC', kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0104', 'Obciążenie silnika %', kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0105', 'Temperatura płynu chłodzącego',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0106', 'Korekta paliwa krótkoterminowa B1',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0107', 'Korekta paliwa długoterminowa B1',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('010C', 'Obroty silnika', kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('010D', 'Prędkość pojazdu', kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('010F', 'Temperatura powietrza dolotowego',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0110', 'Przepływ masy powietrza MAF',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0111', 'Pozycja przepustnicy', kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('011F', 'Czas pracy od uruchomienia',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('012F', 'Poziom paliwa', kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0131', 'Dystans od wyczyszczenia DTC',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('0142', 'Napięcie modułu sterującego',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('015C', 'Temperatura oleju silnikowego',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('015E', 'Chwilowe zużycie paliwa [l/h]',
        kind: DiagnosticCommandKind.liveData),
    DiagnosticCommand('01A6', 'Licznik przebiegu', kind: DiagnosticCommandKind.liveData),
  ];

  /// Tylko odczyt — NIGDY nie wysyłamy `04` (kasowanie DTC).
  static const List<DiagnosticCommand> troubleCodes = <DiagnosticCommand>[
    DiagnosticCommand('03', 'Zapisane kody błędów', kind: DiagnosticCommandKind.dtc),
    DiagnosticCommand('07', 'Oczekujące kody błędów', kind: DiagnosticCommandKind.dtc),
    DiagnosticCommand('0A', 'Trwałe kody błędów', kind: DiagnosticCommandKind.dtc),
  ];

  static const List<DiagnosticCommand> vehicleInfo = <DiagnosticCommand>[
    DiagnosticCommand('0900', 'Obsługiwane informacje o pojeździe',
        kind: DiagnosticCommandKind.vehicleInfo),
    DiagnosticCommand('0901', 'Liczba ramek VIN', kind: DiagnosticCommandKind.vehicleInfo),
    DiagnosticCommand('0902', 'VIN', kind: DiagnosticCommandKind.vehicleInfo, redact: true),
    DiagnosticCommand('0904', 'Identyfikator kalibracji ECU',
        kind: DiagnosticCommandKind.vehicleInfo, redact: true),
    DiagnosticCommand('0906', 'CVN — suma kontrolna kalibracji',
        kind: DiagnosticCommandKind.vehicleInfo),
    DiagnosticCommand('090A', 'Nazwa ECU', kind: DiagnosticCommandKind.vehicleInfo),
  ];

  /// UDS service 0x22 — często wymaga `ATSH 7E0` przed pierwszą komendą.
  static const List<DiagnosticCommand> extended = <DiagnosticCommand>[
    DiagnosticCommand('ATSH 7E0', 'Nagłówek CAN: ECU silnika',
        kind: DiagnosticCommandKind.extended),
    DiagnosticCommand('22F190', 'VIN (UDS)', kind: DiagnosticCommandKind.extended, redact: true),
    DiagnosticCommand('22F187', 'Numer części', kind: DiagnosticCommandKind.extended),
    DiagnosticCommand('22F188', 'Wersja oprogramowania ECU',
        kind: DiagnosticCommandKind.extended),
    DiagnosticCommand('22F18C', 'Numer seryjny ECU',
        kind: DiagnosticCommandKind.extended, redact: true),
    DiagnosticCommand('222101', 'Hyundai/Kia — dane rozszerzone 2101',
        kind: DiagnosticCommandKind.extended),
    DiagnosticCommand('222200', 'VW/Audi — dane rozszerzone 2200',
        kind: DiagnosticCommandKind.extended),
    DiagnosticCommand('22F400', 'Renault/Dacia — dane rozszerzone',
        kind: DiagnosticCommandKind.extended),
  ];

  static const List<DiagnosticCommand> all = <DiagnosticCommand>[
    ...initialize,
    ...supportedPids,
    ...troubleCodes,
    ...vehicleInfo,
    ...liveData,
    ...extended,
  ];
}
