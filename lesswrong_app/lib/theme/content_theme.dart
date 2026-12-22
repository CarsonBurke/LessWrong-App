import 'package:lesswrong_app/theme/app_colors.dart';
import 'package:lesswrong_app/theme/app_typography.dart';
import 'package:lesswrong_app/theme/reading_preferences.dart';
import 'package:material_ui/material_ui.dart';

/// How posts and comments are typeset.
@immutable
class ContentTheme extends ThemeExtension<ContentTheme> {
  ContentTheme({
    required this.body,
    required this.code,
    required this.link,
    required this.blockSpacing,
    required this.isJustified,
    required this.palette,
  });

  factory ContentTheme.from(
    AppPalette palette,
    ReadingPreferences preferences,
  ) {
    final size = preferences.size * preferences.font.scale;
    final body = TextStyle(
      fontFamily: preferences.font.family,
      // Mathematics and unusual scripts fall through to the system's fonts.
      fontSize: size,
      height: preferences.lineHeight / preferences.font.scale,
      color: palette.text,
      leadingDistribution: TextLeadingDistribution.even,
    );
    return ContentTheme(
      body: body,
      code: TextStyle(
        fontFamily: AppTypography.codeFamily,
        fontSize: size * 0.8,
        height: 1.5,
        color: palette.text,
        // Code is quoted character for character, and ligatures hide some.
        fontFeatures: const [
          FontFeature.disable('liga'),
          FontFeature.disable('calt'),
        ],
      ),
      link: palette.accent,
      blockSpacing: preferences.size * 0.95,
      isJustified: preferences.isJustified,
      palette: palette,
    );
  }

  static ContentTheme of(BuildContext context) =>
      Theme.of(context).extension<ContentTheme>()!;

  final TextStyle body;
  final TextStyle code;
  final Color link;

  /// Space between paragraphs.
  final double blockSpacing;
  final bool isJustified;
  final AppPalette palette;

  /// The smaller setting used for comments.
  late final ContentTheme compact = _scaled(0.89);

  /// Smaller again, for footnotes and captions.
  late final ContentTheme small = _scaled(0.8);

  /// Style for a heading of [level], where 1 is the largest.
  TextStyle heading(int level) {
    final factor = switch (level) {
      1 => 1.45,
      2 => 1.28,
      3 => 1.14,
      _ => 1.0,
    };
    return body.copyWith(
      fontSize: body.fontSize! * factor,
      height: 1.25,
      fontWeight: FontWeight.w600,
    );
  }

  ContentTheme _scaled(double factor) => ContentTheme(
    body: body.apply(fontSizeFactor: factor),
    code: code.apply(fontSizeFactor: factor),
    link: link,
    blockSpacing: blockSpacing * factor,
    isJustified: isJustified && factor > 0.85,
    palette: palette,
  );

  ContentTheme muted() => copyWith(
    body: body.copyWith(color: palette.muted),
  );

  @override
  ContentTheme copyWith({TextStyle? body, Color? link}) => ContentTheme(
    body: body ?? this.body,
    code: code,
    link: link ?? this.link,
    blockSpacing: blockSpacing,
    isJustified: isJustified,
    palette: palette,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContentTheme &&
          other.body == body &&
          other.code == code &&
          other.link == link &&
          other.blockSpacing == blockSpacing &&
          other.isJustified == isJustified &&
          other.palette == palette;

  @override
  int get hashCode =>
      Object.hash(body, code, link, blockSpacing, isJustified, palette);

  /// Themes switch rather than blend: tweening would lay out the whole page
  /// anew on every frame.
  @override
  ContentTheme lerp(ContentTheme? other, double t) =>
      t < 0.5 ? this : other ?? this;
}
