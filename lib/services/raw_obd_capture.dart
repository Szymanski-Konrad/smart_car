import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Surowa, nieprzetworzona komunikacja z ELM327 zapisywana do plików JSONL.
///
/// Format: jeden obiekt JSON na linię — metadane na początku, potem ramki:
///   {"type":"meta","ts":"...","data":{...}}
///   {"type":"frame","ts":"...","dir":"tx","raw":"010C\r"}
///   {"type":"frame","ts":"...","dir":"rx","raw":"41 0C 1A F8>"}
///
/// Nagrywamy dosłowne ciągi znaków (łącznie z echem, błędami i znakiem `>`),
/// bez składania chunków — to właśnie surowy strumień potrzebny do analizy.
class RawObdCapture {
  RawObdCapture._();

  static final RawObdCapture instance = RawObdCapture._();

  static const String folderName = 'raw_obd';
  static const String _metaType = 'meta';
  static const String _frameType = 'frame';

  IOSink? _sink;
  String? _activePath;
  int _frameCount = 0;

  /// Liczba ramek widoczna na żywo w panelu diagnostycznym.
  final ValueNotifier<int> frameCountNotifier = ValueNotifier<int>(0);

  /// Ostatnia ramka TX/RX (most recent raw data), aktualizowana na żywo.
  final ValueNotifier<String?> lastFrameNotifier = ValueNotifier<String?>(null);

  bool get isCapturing => _sink != null;
  String? get activePath => _activePath;
  int get frameCount => _frameCount;
  String? get lastFrame => lastFrameNotifier.value;

  Future<String> startCapture({
    String? vin,
    String? note,
    Map<String, dynamic> extra = const <String, dynamic>{},
  }) async {
    await stopCapture();

    final Directory documents = await getApplicationDocumentsDirectory();
    final Directory folder = Directory('${documents.path}/$folderName');
    await folder.create(recursive: true);

    final String stamp = DateTime.now().toUtc().toIso8601String().replaceAll(
      ':',
      '-',
    );
    final File file = File('${folder.path}/raw_$stamp.jsonl');
    _sink = file.openWrite(mode: FileMode.append);
    _activePath = file.path;
    _frameCount = 0;
    frameCountNotifier.value = 0;

    _writeLine(<String, dynamic>{
      'type': _metaType,
      'ts': _timestamp(),
      'data': <String, dynamic>{
        'schema': 1,
        'note': note ?? '',
        'vin': vin ?? '',
        ...extra,
      },
    });
    return file.path;
  }

  void logTx(String raw) => _logFrame('tx', raw);

  void logRx(String raw) => _logFrame('rx', raw);

  void _logFrame(String direction, String raw) {
    final IOSink? sink = _sink;
    if (sink == null) return;
    _writeLine(<String, dynamic>{
      'type': _frameType,
      'ts': _timestamp(),
      'dir': direction,
      'raw': raw,
    });
    _frameCount++;
    frameCountNotifier.value = _frameCount;
    lastFrameNotifier.value = raw;
  }

  void _writeLine(Map<String, dynamic> value) {
    _sink?.writeln(jsonEncode(value));
  }

  Future<void> stopCapture() async {
    final IOSink? sink = _sink;
    if (sink == null) return;
    await sink.flush();
    await sink.close();
    _sink = null;
    _activePath = null;
  }

  Future<List<File>> listSessions() async {
    final Directory documents = await getApplicationDocumentsDirectory();
    final Directory folder = Directory('${documents.path}/$folderName');
    if (!await folder.exists()) return <File>[];
    final List<File> files =
        folder
            .listSync()
            .whereType<File>()
            .where((File file) => file.path.endsWith('.jsonl'))
            .toList()
          ..sort((File a, File b) => b.path.compareTo(a.path));
    return files;
  }

  Future<String> readSession(File file) => file.readAsString();

  /// Udostępnia plik po usunięciu VIN — VIN to dane osobowe i nie powinien
  /// trafiać do zewnętrznej analizy bez wyraźnej zgody.
  Future<void> shareSession(
    File file, {
    bool includeVin = false,
    String? note,
  }) async {
    final File toShare = includeVin ? file : await _redactedCopy(file);
    await SharePlus.instance.share(
      ShareParams(
        files: <XFile>[XFile(toShare.path)],
        subject: 'Surowa komunikacja ELM327',
        text: note ?? 'Plik JSONL z surowymi ramkami OBD-II.',
      ),
    );
  }

  Future<File> _redactedCopy(File source) async {
    final List<String> lines = (await source.readAsString()).split('\n');
    final Directory documents = await getApplicationDocumentsDirectory();
    final Directory folder = Directory('${documents.path}/$folderName/shared');
    await folder.create(recursive: true);
    final File target = File(
      '${folder.path}/${source.uri.pathSegments.last.replaceFirst('.jsonl', '_redacted.jsonl')}',
    );

    final IOSink sink = target.openWrite();
    for (final String line in lines) {
      if (line.trim().isEmpty) continue;
      try {
        final Map<String, dynamic> decoded =
            jsonDecode(line) as Map<String, dynamic>;
        if (decoded['type'] == _metaType) {
          final Object? data = decoded['data'];
          if (data is Map<String, dynamic>) {
            data['vin'] = 'VIN_REDACTED';
          }
        } else if (decoded['type'] == _frameType && decoded['raw'] is String) {
          decoded['raw'] = _redactVin(decoded['raw'] as String);
        }
        sink.writeln(jsonEncode(decoded));
      } on FormatException {
        sink.writeln(line);
      }
    }
    await sink.flush();
    await sink.close();
    return target;
  }

  /// 17 znaków VIN w ramce Mode 09 (np. `49 02 01 57 42 41 ...`).
  static final RegExp _vinPattern = RegExp(r'(?:[A-HJ-NPR-Z0-9]\s?){17}');

  String _redactVin(String raw) => raw.replaceAll(_vinPattern, 'VIN_REDACTED');

  static String _timestamp() => DateTime.now().toUtc().toIso8601String();

  Future<void> deleteSession(File file) async {
    if (file.path == _activePath) await stopCapture();
    if (await file.exists()) await file.delete();
  }
}
