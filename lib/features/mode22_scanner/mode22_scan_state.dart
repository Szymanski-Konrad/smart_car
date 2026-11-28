import 'package:smart_car_old/models/commands/mode22/mode22_scan_result.dart';

enum Mode22ScanPhase {
  /// No scan has been started.
  idle,

  /// Actively probing PIDs.
  scanning,

  /// Paused mid-scan; can be resumed.
  paused,

  /// All requested PIDs have been probed.
  done,
}

/// Immutable state for [Mode22ScanCubit].
class Mode22ScanState {
  const Mode22ScanState({
    this.phase = Mode22ScanPhase.idle,
    this.pendingPids = const [],
    this.currentPid,
    this.results = const [],
    this.errorMessage,
  });

  final Mode22ScanPhase phase;

  /// PIDs still waiting to be probed (4-char uppercase codes).
  final List<String> pendingPids;

  /// The PID currently being probed, or null when idle/done.
  final String? currentPid;

  /// All results collected so far (both found and not-found).
  final List<Mode22ScanResult> results;

  /// Non-null when [phase] is [Mode22ScanPhase.done] and a fatal error occurred.
  final String? errorMessage;

  // ─── Derived ───────────────────────────────────────────────────────────────

  /// Results where the ECU actually returned data.
  List<Mode22ScanResult> get foundResults =>
      results.where((r) => r.found).toList();

  int get totalPids => results.length + pendingPids.length + (currentPid != null ? 1 : 0);
  int get scannedCount => results.length;

  double get progress => totalPids == 0 ? 0.0 : scannedCount / totalPids;

  bool get isScanning => phase == Mode22ScanPhase.scanning;
  bool get isDone => phase == Mode22ScanPhase.done;
  bool get isIdle => phase == Mode22ScanPhase.idle;

  // ─── CopyWith ──────────────────────────────────────────────────────────────

  Mode22ScanState copyWith({
    Mode22ScanPhase? phase,
    List<String>? pendingPids,
    String? Function()? currentPid,
    List<Mode22ScanResult>? results,
    String? Function()? errorMessage,
  }) {
    return Mode22ScanState(
      phase: phase ?? this.phase,
      pendingPids: pendingPids ?? this.pendingPids,
      currentPid: currentPid != null ? currentPid() : this.currentPid,
      results: results ?? this.results,
      errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    );
  }
}
