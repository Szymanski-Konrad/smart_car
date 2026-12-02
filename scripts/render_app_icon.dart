// Renders the smart_car app icon masters (1024x1024 PNG) with dart:ui.
//
// Run from the project root:
//   flutter test scripts/render_app_icon.dart
//
// Outputs:
//   assets/brand/app_icon.png            - full-bleed icon (Android legacy, iOS, web)
//   assets/brand/app_icon_foreground.png - transparent, gauge only (Android adaptive icon)
//
// Palette matches lib/app/resources/app_theme.dart.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

// Palette (AppTheme)
const _bgTop = ui.Color(0xFF1D2333); // surface2
const _bgBottom = ui.Color(0xFF0E1117); // scaffold bg
const _primary = ui.Color(0xFF4A9CC7); // icy blue
const _ok = ui.Color(0xFF4ADE80); // green / success
const _onSurface = ui.Color(0xFFE2E8F0); // needle
const _surface = ui.Color(0xFF161B27); // hub
const _tickMajor = ui.Color(0xFF3D4E6A); // outline
const _tickMinor = ui.Color(0xFF2A3650); // outlineVariant

const _size = 1024.0;

double _deg(double d) => d * math.pi / 180;

ui.Offset _polar(ui.Offset c, double r, double deg) =>
    c + ui.Offset(r * math.cos(_deg(deg)), r * math.sin(_deg(deg)));

/// Paints the telemetry gauge. [r] is the arc radius; every other dimension
/// scales with it so the same drawing serves full-bleed and foreground icons.
void _paintGauge(ui.Canvas canvas, ui.Offset c, double r) {
  final s = r / 320; // scale relative to the master full-bleed icon
  const start = 135.0; // down-left
  const sweep = 270.0; // classic gauge sweep, through 12 o'clock
  final end = start + sweep; // 405 == 45 (down-right)
  final arcRect = ui.Rect.fromCircle(center: c, radius: r);

  // Arc: icy blue base, green connected zone on the last 55 degrees.
  final arcPaint = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = 44 * s
    ..strokeCap = ui.StrokeCap.butt
    ..color = _primary;
  canvas.drawArc(arcRect, _deg(start), _deg(sweep), false, arcPaint);

  final zonePaint = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..strokeWidth = 44 * s
    ..strokeCap = ui.StrokeCap.butt
    ..color = _ok;
  canvas.drawArc(arcRect, _deg(end - 55), _deg(55), false, zonePaint);

  // Round caps only at the two extreme ends (blue start, green end).
  canvas.drawCircle(_polar(c, r, start), 22 * s,
      ui.Paint()..color = _primary);
  canvas.drawCircle(_polar(c, r, end), 22 * s, ui.Paint()..color = _ok);

  // Ticks.
  final majorPaint = ui.Paint()
    ..color = _tickMajor
    ..strokeWidth = 12 * s
    ..strokeCap = ui.StrokeCap.round;
  final minorPaint = ui.Paint()
    ..color = _tickMinor
    ..strokeWidth = 6 * s
    ..strokeCap = ui.StrokeCap.round;
  for (var a = start; a <= end + 0.001; a += 15) {
    final major = ((a - start) % 30).abs() < 0.001;
    final paint = major ? majorPaint : minorPaint;
    final outer = r + (major ? 64 : 52) * s;
    canvas.drawLine(_polar(c, r + 34 * s, a), _polar(c, outer, a), paint);
  }

  // Needle at ~66% of the sweep (up-right), with a short tail.
  const frac = 0.66;
  final angle = start + frac * sweep;
  final dir = ui.Offset(math.cos(_deg(angle)), math.sin(_deg(angle)));
  final perp = ui.Offset(-dir.dy, dir.dx);
  final tip = c + dir * (r - 90 * s);
  final tail = c - dir * 36 * s;
  final p1 = c + perp * 20 * s;
  final p2 = c - perp * 20 * s;
  final path = ui.Path()
    ..moveTo(tail.dx, tail.dy)
    ..lineTo(p1.dx, p1.dy)
    ..lineTo(tip.dx, tip.dy)
    ..lineTo(p2.dx, p2.dy)
    ..close();
  canvas.drawPath(path, ui.Paint()..color = _onSurface);

  // Hub: dark dial center, blue ring, green connected dot.
  canvas.drawCircle(c, 58 * s, ui.Paint()..color = _surface);
  canvas.drawCircle(
    c,
    58 * s,
    ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = 12 * s
      ..color = _primary,
  );
  canvas.drawCircle(c, 24 * s, ui.Paint()..color = _ok);
}

Future<void> _render(String path, {required bool background}) async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, ui.Rect.fromLTWH(0, 0, _size, _size));

  if (background) {
    // Full-bleed dark background; the OS applies the squircle/rounded mask.
    canvas.drawRect(
      ui.Rect.fromLTWH(0, 0, _size, _size),
      ui.Paint()
        ..shader = ui.Gradient.radial(
          const ui.Offset(_size / 2, _size / 2 - 140),
          950,
          [_bgTop, _bgBottom],
        ),
    );
    _paintGauge(canvas, const ui.Offset(_size / 2, 580), 320);
  } else {
    // Adaptive-icon foreground: transparent, content inside the ~66% safe zone.
    _paintGauge(canvas, const ui.Offset(_size / 2, _size / 2), 250);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(_size.toInt(), _size.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).writeAsBytes(data!.buffer.asUint8List());
}

void main() {
  test('render app icon masters', () async {
    await Directory('assets/brand').create(recursive: true);
    await _render('assets/brand/app_icon.png', background: true);
    await _render('assets/brand/app_icon_foreground.png', background: false);
  });
}
