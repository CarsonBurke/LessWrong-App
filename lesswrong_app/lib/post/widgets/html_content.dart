import 'package:flutter/material.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:url_launcher/url_launcher.dart';

/// Renders LessWrong's post and comment HTML using the app's type scale.
///
/// All styling is derived from the ambient [ThemeData], so rendered prose
/// matches the surrounding Flutter widgets in both brightnesses.
class HtmlContent extends StatelessWidget {
  const HtmlContent({required this.data, this.baseStyle, super.key});

  final String data;

  /// Text style for body copy. Defaults to `textTheme.bodyLarge`.
  final TextStyle? baseStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final l10n = context.l10n;
    final base = baseStyle ?? theme.textTheme.bodyLarge!;

    return Html(
      data: data,
      onLinkTap: (url, _, _) => _openLink(url, messenger, l10n),
      style: _styles(theme, base),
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
        fontSize: FontSize(base.fontSize! - 3),
        color: colors.onSurfaceVariant,
        textAlign: TextAlign.center,
      ),
    };
  }
}
