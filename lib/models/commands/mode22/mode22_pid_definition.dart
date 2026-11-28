import 'package:smart_car_old/models/commands/mode22/mode22_scan_result.dart';

/// Abstract definition of a Mode 22 manufacturer-specific PID.
///
/// Implement this to describe a known PID:
/// ```dart
/// class VagBoostPressure extends Mode22PidDefinition {
///   const VagBoostPressure();
///
///   @override String get pidCode    => 'F441';
///   @override String get name       => 'Boost pressure';
///   @override String get unit       => 'kPa';
///   @override double get minValue   => 0;
///   @override double get maxValue   => 400;
///
///   @override double parse(List<int> bytes) =>
///       (bytes[0] * 256 + bytes[1]) * 0.012166;
/// }
/// ```
abstract class Mode22PidDefinition {
  const Mode22PidDefinition();

  /// 4-char uppercase PID code matching [Mode22ScanResult.pidCode].
  String get pidCode;

  String get name;
  String get description;

  /// Engineering unit label, e.g. `'kPa'`, `'°C'`, `'rpm'`.
  String get unit;

  double get minValue;
  double get maxValue;

  /// Convert raw ELM327 payload bytes to an engineering value.
  ///
  /// [bytes] contains only the data bytes — the `62 XX YY` prefix has been
  /// stripped before this is called.  Will never be empty.
  double parse(List<int> bytes);

  /// Human-readable string for [value]. Override for custom formatting.
  String format(double value) => '${value.toStringAsFixed(2)} $unit';

  /// Convenience: parse directly from a [Mode22ScanResult].
  /// Returns `null` if [result] is not [Mode22ScanResult.found] or bytes
  /// are insufficient for this definition.
  double? parseResult(Mode22ScanResult result) {
    if (!result.found || result.rawBytes.isEmpty) return null;
    try {
      return parse(result.rawBytes);
    } catch (_) {
      return null;
    }
  }
}
