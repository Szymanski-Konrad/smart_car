/// Status of a single Mode 22 PID probe attempt.
enum Mode22ScanStatus {
  /// ECU replied with `62 XX YY [data]` — PID is supported and has data.
  found,

  /// ECU replied with `7F 22 31` — PID address is not supported / out of range.
  notSupported,

  /// ECU replied with `7F 22 22` — conditions not met (engine off, etc.).
  conditionsNotMet,

  /// ELM327 returned `NO DATA` — no ECU responded within the timeout.
  noData,

  /// No prompt character received within the expected window.
  timeout,
}

/// Result of probing a single Mode 22 PID address.
class Mode22ScanResult {
  const Mode22ScanResult({
    required this.pidCode,
    required this.status,
    this.rawBytes = const [],
    required this.timestamp,
  });

  /// 4-char uppercase PID code, e.g. `'F441'`.
  final String pidCode;

  final Mode22ScanStatus status;

  /// Payload bytes from the ECU response.  Non-empty only when [found] is true.
  final List<int> rawBytes;

  final DateTime timestamp;

  bool get found => status == Mode22ScanStatus.found;

  /// The full 6-char Mode 22 command wire string (without `\r\n`).
  String get wireCommand => '22$pidCode';

  @override
  String toString() =>
      'Mode22ScanResult($pidCode, $status, bytes: $rawBytes)';
}
