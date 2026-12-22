/// The spacing scale used throughout the app.
///
/// Sticking to these steps keeps rhythm consistent and makes it obvious when a
/// layout is drifting away from the grid.
abstract final class AppSpacing {
  /// 2pt, for hairline gaps between text lines.
  static const xxs = 2.0;

  /// 4pt.
  static const xs = 4.0;

  /// 8pt.
  static const sm = 8.0;

  /// 12pt.
  static const md = 12.0;

  /// 16pt — the default gutter.
  static const lg = 16.0;

  /// 24pt.
  static const xl = 24.0;

  /// 32pt.
  static const xxl = 32.0;

  /// The gutter beside long-form text, slightly wider than the interface's.
  static const readingGutter = 20.0;

  /// Maximum measure for body copy. Wider than this and long-form text becomes
  /// tiring to read on tablets and desktop.
  static const readableWidth = 680.0;

  /// Horizontal offset applied per level of comment nesting.
  static const commentIndent = 12.0;

  /// Nesting levels past which comments stop indenting further.
  static const maxCommentDepth = 7;

  /// Corner radius of cards, sheets and images.
  static const radius = 12.0;

  /// The smallest comfortable touch target.
  static const minTouchTarget = 48.0;
}
