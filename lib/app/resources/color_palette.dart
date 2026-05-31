import 'package:flutter/material.dart';
import 'package:smart_car/app/resources/app_theme.dart';

@immutable
abstract class ColorPalette {
  const ColorPalette._();

  static const normal = AppTheme.primary; // icy blue
  static const warning = AppTheme.secondary; // amber-orange
  static const danger = AppTheme.error; // red
}
