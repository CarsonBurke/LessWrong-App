import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/theme/app_colors.dart';
import 'package:lesswrong_app/theme/app_typography.dart';

/// Typefaces offered for long-form text. [scale] evens out how large each
/// looks at the same nominal size.
enum ReadingFont {
  etBook('ET Book', AppTypography.displayFamily, 1.08),
  literata('Literata', 'Literata', 0.95),
  atkinson('Atkinson Hyperlegible', 'AtkinsonHyperlegible', 0.98),
  inter('Inter', AppTypography.interfaceFamily, 0.94);

  const ReadingFont(this.label, this.family, this.scale);

  /// Proper names, the same in every language.
  final String label;
  final String family;
  final double scale;
}

enum ReadingTheme {
  /// Follows the device, using [light] by day and [dark] by night.
  system(null),
  light(AppPalette.light),
  sepia(AppPalette.sepia),
  dark(AppPalette.dark),
  black(AppPalette.black);

  const ReadingTheme(this.palette);

  final AppPalette? palette;
}

/// How the reader likes their text set.
class ReadingPreferences extends Equatable {
  const ReadingPreferences({
    this.font = ReadingFont.etBook,
    this.size = 18,
    this.lineHeight = 1.5,
    this.isJustified = false,
  });

  static const minSize = 14.0;
  static const maxSize = 28.0;
  static const minLineHeight = 1.25;
  static const maxLineHeight = 2.0;

  final ReadingFont font;

  /// Nominal size of body text. Applied on top of the system's own scaling.
  final double size;
  final double lineHeight;
  final bool isJustified;

  ReadingPreferences copyWith({
    ReadingFont? font,
    double? size,
    double? lineHeight,
    bool? isJustified,
  }) => ReadingPreferences(
    font: font ?? this.font,
    size: size ?? this.size,
    lineHeight: lineHeight ?? this.lineHeight,
    isJustified: isJustified ?? this.isJustified,
  );

  @override
  List<Object?> get props => [font, size, lineHeight, isJustified];
}
