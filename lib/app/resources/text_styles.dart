import 'package:flutter/material.dart';
import 'package:smart_car_old/app/resources/app_theme.dart';

abstract class TextStyles {
  TextStyles._();

  static const valueTextStyle = TextStyle(
    fontSize: 20.0,
    fontWeight: FontWeight.bold,
  );

  static const smallValueTextStyle = TextStyle(
    fontSize: 16.0,
    fontWeight: FontWeight.normal,
    color: AppTheme.secondary,
  );

  static const descriptionTextStyle = TextStyle(
    fontSize: 16.0,
    fontStyle: FontStyle.italic,
  );
}
