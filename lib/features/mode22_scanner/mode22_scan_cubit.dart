import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:smart_car_old/features/mode22_scanner/mode22_scan_state.dart';
import 'package:smart_car_old/models/commands/mode22/mode22_scan_result.dart';

/// Orchestrates a Mode 22 scan session.
///
/// The cubit is **transport-agnostic**: it receives raw ELM327 response strings
/// via [onResponse] and sends commands via the injected [_sendCommand] function.
/// This means it works both during a live OBD session (fed by
/// `LiveDataCubit._onDataReceived`) and in a standalone scan (fed directly from
/// `BTConnection`).
///
/// ### Typical integration
/// ```dart
/// final scanner = Mode22ScanCubit(
///   sendCommand: (cmd) => BTConnection().sendCommand(cmd),
/// );
///
/// // In LiveDataCubit._onDataReceived:
/// if (dataString.startsWith('62') || dataString.contains('NO DATA') ...) {
///   GlobalBlocs.mode22Scanner?.onResponse(dataString);
/// }
///
/// // Start a scan:
/// scanner.start(Mode22ScanRange.hexRange(0xF400, 0xF4FF));
/// ```
class Mode22ScanCubit extends Cubit<Mode22ScanState> {
  Mode22ScanCubit({
    required Future<void> Function(String command) sendCommand,

    /// How long to wait for a `>` prompt before declaring a timeout.
    this.commandTimeoutMs = 900,
  })  : _sendCommand = sendCommand,
        super(const Mode22ScanState());

  final Future<void> Function(String) _sendCommand;
  final int commandTimeoutMs;

  Timer? _timeoutTimer;

  // ─── Public API ────────────────────────────────────────────────────────────

  /// Start (or restart) a scan over [pidCodes].
  ///
  /// [pidCodes] is a list of 4-char uppercase codes, e.g. `['F440', 'F441']`.
  /// Use [Mode22ScanRange] helpers to build common ranges.
  Future<void> start(List<String> pidCodes) async {
    if (pidCodes.isEmpty) return;
    if (state.isScanning) await stop();

    emit(Mode22ScanState(
      phase: Mode22ScanPhase.scanning,
      pendingPids: List<String>.from(pidCodes),
      results: const [],
    ));

    await _probeNext();
  }

  /// Pause an in-progress scan after the current probe completes.
  void pause() {
    if (!state.isScanning) return;
    _cancelTimeout();
    emit(state.copyWith(phase: Mode22ScanPhase.paused));
  }

  /// Resume a paused scan.
  Future<void> resume() async {
    if (state.phase != Mode22ScanPhase.paused) return;
    emit(state.copyWith(phase: Mode22ScanPhase.scanning));
    await _probeNext();
  }

  /// Stop the scan and reset to idle, discarding pending PIDs.
  Future<void> stop() async {
    _cancelTimeout();
    emit(const Mode22ScanState(phase: Mode22ScanPhase.idle));
  }

  // ─── Response ingestion ────────────────────────────────────────────────────

  /// Feed a raw ELM327 response line into the scanner.
  ///
  /// Call this from wherever BT data is received whenever a scan is active.
  /// Lines that are not scan-relevant are silently ignored.
  void onResponse(String raw) {
    if (!state.isScanning) return;
    final s = raw.trim().toUpperCase();

    // Ignore pure prompt characters — handled by the timeout/flow logic
    if (s == '>') return;

    final current = state.currentPid;
    if (current == null) return;

    _cancelTimeout();
    _recordResult(_classify(s, current));
  }

  // Notify that the ELM prompt `>` has been received for the current command.
  // Call this in addition to [onResponse] so the scanner can advance even when
  // the ECU returns nothing other than the prompt.
  void onPrompt() {
    if (!state.isScanning) return;
    final current = state.currentPid;
    if (current == null) return;

    _cancelTimeout();

    // If we already recorded this PID's result (via onResponse), just advance.
    // Otherwise record a noData result.
    final alreadyRecorded = state.results.any((r) => r.pidCode == current);
    if (!alreadyRecorded) {
      _recordResult(Mode22ScanResult(
        pidCode: current,
        status: Mode22ScanStatus.noData,
        timestamp: DateTime.now(),
      ));
    } else {
      // Result recorded, move on
      _advance();
    }
  }

  // ─── Internal ──────────────────────────────────────────────────────────────

  /// Classify a raw response line for [pidCode].
  Mode22ScanResult _classify(String raw, String pidCode) {
    final now = DateTime.now();

    // Success: starts with 62 followed by the 4-char PID echo
    if (raw.startsWith('62${pidCode.toUpperCase()}')) {
      final hex = raw.substring(6); // skip '62XXYY'
      final bytes = <int>[];
      for (int i = 0; i + 1 < hex.length; i += 2) {
        final b = int.tryParse(hex.substring(i, i + 2), radix: 16);
        if (b != null) bytes.add(b);
      }
      return Mode22ScanResult(
        pidCode: pidCode,
        status: Mode22ScanStatus.found,
        rawBytes: bytes,
        timestamp: now,
      );
    }

    // Negative response: 7F 22 XX
    if (raw.startsWith('7F22')) {
      final nrc = raw.length >= 6
          ? int.tryParse(raw.substring(4, 6), radix: 16)
          : null;
      final status = nrc == 0x22
          ? Mode22ScanStatus.conditionsNotMet
          : Mode22ScanStatus.notSupported;
      return Mode22ScanResult(
        pidCode: pidCode,
        status: status,
        timestamp: now,
      );
    }

    // ELM NO DATA
    if (raw.contains('NODATA') || raw.contains('NO DATA')) {
      return Mode22ScanResult(
        pidCode: pidCode,
        status: Mode22ScanStatus.noData,
        timestamp: now,
      );
    }

    // Anything else — treat as not supported
    return Mode22ScanResult(
      pidCode: pidCode,
      status: Mode22ScanStatus.notSupported,
      timestamp: now,
    );
  }

  void _recordResult(Mode22ScanResult result) {
    final updated = List<Mode22ScanResult>.from(state.results)..add(result);
    emit(state.copyWith(
      results: updated,
      currentPid: () => null,
    ));
    _advance();
  }

  Future<void> _probeNext() async {
    if (!state.isScanning) return;

    final pending = List<String>.from(state.pendingPids);
    if (pending.isEmpty) {
      emit(state.copyWith(
        phase: Mode22ScanPhase.done,
        currentPid: () => null,
        pendingPids: const [],
      ));
      return;
    }

    final next = pending.removeAt(0);
    emit(state.copyWith(
      pendingPids: pending,
      currentPid: () => next,
    ));

    _armTimeout(next);
    await _sendCommand('22$next');
  }

  void _advance() {
    if (state.isScanning) {
      _probeNext();
    }
  }

  void _armTimeout(String pidCode) {
    _cancelTimeout();
    _timeoutTimer = Timer(Duration(milliseconds: commandTimeoutMs), () {
      if (!state.isScanning) return;
      final current = state.currentPid;
      if (current != pidCode) return;

      _recordResult(Mode22ScanResult(
        pidCode: pidCode,
        status: Mode22ScanStatus.timeout,
        timestamp: DateTime.now(),
      ));
    });
  }

  void _cancelTimeout() {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
  }

  @override
  Future<void> close() {
    _cancelTimeout();
    return super.close();
  }
}

// ─── PID range helpers ────────────────────────────────────────────────────────

/// Helpers for generating lists of Mode 22 PID codes to scan.
abstract class Mode22ScanRange {
  /// All PIDs in an inclusive hex range, e.g. `hexRange(0xF400, 0xF4FF)`.
  static List<String> hexRange(int from, int to) {
    assert(from >= 0 && to <= 0xFFFF && from <= to);
    return [
      for (int i = from; i <= to; i++)
        i.toRadixString(16).padLeft(4, '0').toUpperCase(),
    ];
  }

  /// An explicit list of 4-char PID codes.
  static List<String> explicit(List<String> pids) =>
      pids.map((p) => p.toUpperCase().padLeft(4, '0')).toList();

  /// Common VAG (VW / Audi / Skoda / Seat) diagnostic range F400–F4FF.
  static List<String> vag() => hexRange(0xF400, 0xF4FF);

  /// Common BMW range 2D00–2DFF.
  static List<String> bmw() => hexRange(0x2D00, 0x2DFF);

  /// Common Toyota range 2100–21FF.
  static List<String> toyota() => hexRange(0x2100, 0x21FF);
}
