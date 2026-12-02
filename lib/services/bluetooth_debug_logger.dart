import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_mailer/flutter_mailer.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Poziom wpisu w logu komunikacji Bluetooth / OBD.
enum BtLogLevel {
  info('INFO'),
  connect('CONNECT'),
  success('OK'),
  error('ERROR'),
  sent('SENT'),
  received('RECV');

  const BtLogLevel(this.label);

  final String label;
}

/// Pojedynczy wpis w logu komunikacji.
class BtLogEntry {
  BtLogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
    this.source = 'BT',
  });

  final DateTime timestamp;
  final BtLogLevel level;
  final String message;
  final String source;

  String get timeLabel {
    final d = timestamp;
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(d.day)}.${two(d.month)}.${d.year} '
        '${two(d.hour)}:${two(d.minute)}:${two(d.second)}.'
        '${d.millisecond.toString().padLeft(3, '0')}';
  }

  String get fileLine =>
      '[$timeLabel] [${level.label}]${source.isEmpty ? '' : ' [$source]'} $message';
}

/// Serwis rejestrujący całą komunikację Bluetooth z adapterem OBD II.
///
/// Zapisuje wpisy do pliku tekstowego w katalogu dokumentów aplikacji
/// (`bt_debug_logs`) oraz udostępnia strumień wpisów na żywo dla UI.
class BluetoothDebugLogger {
  BluetoothDebugLogger._();

  static final BluetoothDebugLogger instance = BluetoothDebugLogger._();

  /// Maksymalna liczba wpisów trzymanych w pamięci (widok na żywo).
  static const int maxEntries = 500;

  static const Duration _flushInterval = Duration(seconds: 2);
  static const String _recipient = 'hunteelar.programowanie@gmail.com';

  /// Wpisy widoczne na żywo w ustawieniach i na ekranie danych.
  final ValueNotifier<List<BtLogEntry>> entries = ValueNotifier<List<BtLogEntry>>(
    <BtLogEntry>[],
  );

  final List<String> _pending = <String>[];
  Directory? _logsDirectory;
  Timer? _flushTimer;
  bool _isFlushing = false;
  bool _initialized = false;

  /// Inicjalizuje katalog logów oraz okresowe zapisywanie na dysk.
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    _logsDirectory = await _getLogsDirectory();
    _flushTimer = Timer.periodic(_flushInterval, (_) => flush());
    info('Logger komunikacji Bluetooth uruchomiony', source: 'APP');
  }

  /// Zapisz wpis do logu (pamięć + plik).
  void log(
    BtLogLevel level,
    String message, {
    String source = 'BT',
  }) {
    final entry = BtLogEntry(
      timestamp: DateTime.now(),
      level: level,
      message: message,
      source: source,
    );

    final next = List<BtLogEntry>.from(entries.value)..add(entry);
    if (next.length > maxEntries) {
      next.removeRange(0, next.length - maxEntries);
    }
    entries.value = next;

    _pending.add(entry.fileLine);
  }

  void connectionAttempt(String address) =>
      log(BtLogLevel.connect, 'Próba połączenia z $address');

  void connectionSuccess(String address) {
    log(BtLogLevel.success, 'Połączono z urządzeniem $address');
    flush(); // zapisujemy stan połączenia natychmiast
  }

  void connectionFailed(String reason) {
    log(BtLogLevel.error, 'Nie udało się połączyć: $reason');
    flush(); // błąd połączenia musi przetrwać nawet nagłe zamknięcie appki
  }

  void disconnected() {
    log(BtLogLevel.info, 'Połączenie Bluetooth zamknięte');
    flush();
  }

  void commandSent(String command) => log(BtLogLevel.sent, command);

  void dataReceived(String data) => log(BtLogLevel.received, data);

  void error(String message) {
    log(BtLogLevel.error, message, source: 'OBD');
    _captureToSentry(message, source: 'OBD');
  }

  void info(String message, {String source = 'BT'}) =>
      log(BtLogLevel.info, message, source: source);

  /// Capture error message to Sentry.
  Future<void> _captureToSentry(String message, {String source = 'BT'}) async {
    try {
      await Sentry.captureMessage(
        'Bluetooth Debug Logger: $message',
        level: SentryLevel.error,
      );
    } catch (_) {
      // Silently fail — Sentry capture should never break the logger.
    }
  }

  /// Wymuś zapis oczekujących wpisów do pliku.
  Future<void> flush() async {
    if (_isFlushing || _pending.isEmpty) return;
    _isFlushing = true;

    final lines = List<String>.from(_pending);
    _pending.clear();

    try {
      final file = await _currentLogFile();
      await file.writeAsString(
        '${lines.join('\n')}\n',
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // Zachowaj wpisy w kolejności oryginalnej, aby nie stracić logów.
      _pending.insertAll(0, lines);
    } finally {
      _isFlushing = false;
    }
  }

  /// Zwraca ścieżki wszystkich plików z logami (najnowsze pierwsze).
  Future<List<String>> exportLogPaths() async {
    await flush();
    final dir = _logsDirectory ??= await _getLogsDirectory();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.log'))
        .toList();
    files.sort((a, b) => b.path.compareTo(a.path));
    return files.map((file) => file.path).toList();
  }

  /// Udostępnij pliki z logami (systemowy arkusz udostępniania).
  Future<void> shareLogs() async {
    final paths = await exportLogPaths();
    if (paths.isEmpty) {
      info('Brak plików logów do udostępnienia', source: 'APP');
      return;
    }

    await SharePlus.instance.share(
      ShareParams(
        files: [for (final path in paths) XFile(path)],
        text: 'Logi komunikacji Bluetooth / OBD',
      ),
    );
  }

  /// Wyślij pliki z logami e-mailem.
  Future<void> emailLogs() async {
    final paths = await exportLogPaths();
    if (paths.isEmpty) {
      info('Brak plików logów do wysyłki', source: 'APP');
      return;
    }

    final mailOptions = MailOptions(
      body: 'W załączniku znajdują się logi komunikacji Bluetooth / OBD.',
      subject: 'Smart Car - logi Bluetooth',
      recipients: const [_recipient],
      isHTML: false,
      attachments: paths,
    );

    await FlutterMailer.send(mailOptions);
  }

  /// Wyczyść widok na żywo oraz wszystkie zapisane pliki logów.
  Future<void> clearLogs() async {
    _pending.clear();
    entries.value = <BtLogEntry>[];

    final dir = _logsDirectory ??= await _getLogsDirectory();
    for (final file in dir.listSync().whereType<File>()) {
      if (file.path.endsWith('.log')) {
        await file.delete();
      }
    }
    info('Logi zostały wyczyszczone', source: 'APP');
  }

  Future<Directory> _getLogsDirectory() async {
    final documents = await getApplicationDocumentsDirectory();
    final dir = Directory('${documents.path}/bt_debug_logs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> _currentLogFile() async {
    final dir = _logsDirectory ??= await _getLogsDirectory();
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    final name =
        'bt_debug_${now.year}-${two(now.month)}-${two(now.day)}.log';
    return File('${dir.path}/$name');
  }

  /// Zatrzymuje okresowe zapisywanie logów (np. przy zamykaniu aplikacji).
  void dispose() {
    _flushTimer?.cancel();
    _flushTimer = null;
    flush();
  }
}
