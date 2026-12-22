import 'package:flutter/widgets.dart';

/// How tall text gets, for where its room has to be set aside in advance.
///
/// Android enlarges small text more than large text. Scaling a height, as
/// though it were a font size, therefore gives too little.
extension TextHeight on TextScaler {
  double heightOf(TextStyle style, {int lines = 1}) =>
      (scale(style.fontSize!) * (style.height ?? 1.2)).ceilToDouble() * lines;
}
