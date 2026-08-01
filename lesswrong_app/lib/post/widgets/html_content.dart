import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders LessWrong's post and comment HTML using the app's type scale.
///
/// All styling is derived from the ambient [ThemeData], so rendered prose
/// matches the surrounding Flutter widgets in both brightnesses.
class HtmlContent extends StatefulWidget {
  const HtmlContent({required this.data, this.baseStyle, super.key})
    : documentElement = null;

  /// Renders an already-parsed document, avoiding DOM parsing as the content
  /// enters the viewport.
  const HtmlContent.fromElement({
    required this.documentElement,
    this.baseStyle,
    super.key,
  }) : data = null;

  final String? data;
  final dom.Element? documentElement;

  /// Text style for body copy. Defaults to `textTheme.bodyLarge`.
  final TextStyle? baseStyle;

  @override
  State<HtmlContent> createState() => _HtmlContentState();
}

class _HtmlContentState extends State<HtmlContent> {
  /// `flutter_html` otherwise creates a new anchor key whenever a parent
  /// rebuilds, replacing its render subtree and repeating expensive layout.
  final GlobalKey _anchorKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final base = widget.baseStyle ?? theme.textTheme.bodyLarge!;

    Future<void> onLinkTap(String? url, _, _) =>
        _openLink(url, messenger, l10n);
    final styles = _styles(theme, base);
    final documentElement = widget.documentElement;

    if (documentElement != null) {
      return Html.fromElement(
        anchorKey: _anchorKey,
        documentElement: documentElement,
        onLinkTap: onLinkTap,
        style: styles,
      );
    }

    return Html(
      anchorKey: _anchorKey,
      data: widget.data,
      onLinkTap: onLinkTap,
      style: styles,
    );
  }

  Future<void> _openLink(
    String? url,
    ScaffoldMessengerState messenger,
    AppLocalizations l10n,
  ) async {
    final uri = url == null ? null : Uri.tryParse(url);
    final opened =
        uri != null &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);

    if (!opened) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.postOpenFailed)));
    }
  }

  Map<String, Style> _styles(ThemeData theme, TextStyle base) {
    final colors = theme.colorScheme;
    final heading = base.copyWith(color: colors.onSurface, height: 1.3);

    Style styleFrom(TextStyle style) => Style(
      fontFamily: style.fontFamily,
      fontSize: FontSize(style.fontSize ?? 16),
      lineHeight: LineHeight(style.height ?? 1.5),
      fontWeight: style.fontWeight,
      color: style.color,
    );

    return {
      'body': styleFrom(base).copyWith(
        margin: Margins.zero,
        padding: HtmlPaddings.zero,
      ),
      // flutter_html 3.0 treats percentage widths as raw logical pixels.
      // LessWrong's resized figures therefore collapse (for example 26% to
      // 26 px), forcing captions into one-character lines. Let block layout
      // use the available reader width and remove the browser's 40 px inset.
      'figure': Style(
        display: Display.block,
        width: Width.auto(),
        margin: Margins.symmetric(vertical: AppSpacing.lg),
      ),
      'a': Style(color: colors.primary, textDecoration: TextDecoration.none),
      'h1': styleFrom(heading).copyWith(
        fontSize: FontSize(base.fontSize! + 8),
      ),
      'h2': styleFrom(heading).copyWith(
        fontSize: FontSize(base.fontSize! + 5),
      ),
      'h3': styleFrom(heading).copyWith(
        fontSize: FontSize(base.fontSize! + 2),
      ),
      'blockquote': Style(
        border: Border(
          left: BorderSide(color: colors.outlineVariant, width: 3),
        ),
        padding: HtmlPaddings.only(left: AppSpacing.lg),
        margin: Margins.symmetric(vertical: AppSpacing.sm),
        fontStyle: FontStyle.italic,
        color: colors.onSurfaceVariant,
      ),
      'code': Style(
        backgroundColor: colors.surfaceContainerHigh,
        fontFamily: 'monospace',
        fontSize: FontSize(base.fontSize! - 2),
        color: colors.onSurface,
      ),
      'pre': Style(
        backgroundColor: colors.surfaceContainerHigh,
        padding: HtmlPaddings.all(AppSpacing.md),
        margin: Margins.symmetric(vertical: AppSpacing.sm),
        fontFamily: 'monospace',
        fontSize: FontSize(base.fontSize! - 2),
      ),
      'hr': Style(
        border: Border(top: BorderSide(color: colors.outlineVariant)),
        margin: Margins.symmetric(vertical: AppSpacing.lg),
      ),
      'figcaption': styleFrom(base).copyWith(
        width: Width.auto(),
        fontSize: FontSize(base.fontSize! - 3),
        color: colors.onSurfaceVariant,
        textAlign: TextAlign.center,
      ),
    };
  }
}
