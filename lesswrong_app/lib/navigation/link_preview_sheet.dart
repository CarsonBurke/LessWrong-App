import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Shows where a link leads without leaving the page: a summary of a post,
/// comment, topic or person, and what can be done with the address.
Future<void> showLinkPreview(BuildContext context, String href) async {
  final target = Uri.tryParse(href.trim());
  if (target == null) return context.showMessage(context.l10n.postOpenFailed);
  HapticFeedback.selectionClick().ignore();
  final uri = ApiConfig.baseUri.resolveUri(target);
  final location = SiteLinks.resolve(uri);
  await showActionSheet(
    context,
    header: _LinkPreview(uri: uri, location: location),
    actions: [
      SheetAction(
        icon: Icons.arrow_forward_rounded,
        label: context.l10n.open,
        onSelected: () => unawaited(openLink(context, href)),
      ),
      if (location != null)
        SheetAction(
          icon: Icons.open_in_browser_rounded,
          label: context.l10n.openInBrowser,
          onSelected: () => unawaited(openInBrowser(context, uri)),
        ),
      SheetAction(
        icon: Icons.copy_rounded,
        label: context.l10n.copyLink,
        onSelected: () => unawaited(copyLink(context, uri.toString())),
      ),
      SheetAction(
        icon: Icons.share_outlined,
        label: context.l10n.share,
        onSelected: () =>
            unawaited(SharePlus.instance.share(ShareParams(uri: uri))),
      ),
    ],
  );
}

typedef _Preview = ({String title, String subtitle, String html});

class _LinkPreview extends StatefulWidget {
  const _LinkPreview({required this.uri, required this.location});

  final Uri uri;
  final String? location;

  @override
  State<_LinkPreview> createState() => _LinkPreviewState();
}

class _LinkPreviewState extends State<_LinkPreview> {
  late final Future<_Preview>? _preview = _load();

  Future<_Preview>? _load() {
    final location = widget.location;
    if (location == null) return null;
    final uri = Uri.parse(location);
    return switch ((uri.pathSegments, uri.queryParameters['commentId'])) {
      ([...], final commentId?) => _comment(commentId),
      (['posts', 'by-slug', _], _) => null,
      (['posts', final id, ...], _) => _post(id),
      (['s', _, 'p', final id], _) => _post(id),
      (['w', final slug], _) => _topic(slug),
      (['users', final slug], _) => _user(slug),
      _ => null,
    };
  }

  Future<_Preview> _post(String id) async {
    final post = await getIt<PostsRepository>().fetchPostBrief(id);
    return (
      title: post.title,
      subtitle: [
        ?post.author?.displayName,
        if (mounted) context.l10n.postKarma(post.votes.score),
        if (post.readMinutes case final minutes? when mounted)
          context.l10n.postReadingTime(minutes),
      ].join(' · '),
      html: _escape(post.excerpt),
    );
  }

  Future<_Preview> _comment(String id) async {
    final comment = await getIt<CommentsRepository>().fetchComment(id);
    return (
      title: comment.postTitle,
      subtitle: [
        ?comment.author?.displayName,
        if (mounted) context.l10n.postKarma(comment.votes.score),
      ].join(' · '),
      html: comment.html,
    );
  }

  Future<_Preview> _topic(String slug) async {
    final page = (await getIt<TagsRepository>().watchPage(slug).first).data;
    return (
      title: page.tag.name,
      subtitle: mounted ? context.l10n.postCount(page.tag.postCount) : '',
      html: page.html,
    );
  }

  Future<_Preview> _user(String slug) async {
    final user = (await getIt<UsersRepository>().watchProfile(slug).first).data;
    return (
      title: user.brief.displayName,
      subtitle: mounted ? context.l10n.postKarma(user.brief.karma) : '',
      html: user.bioHtml,
    );
  }

  static String _escape(String text) =>
      '<p>${text.replaceAll('&', '&amp;').replaceAll('<', '&lt;')}</p>';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final address = Text(
      widget.uri.toString(),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: _preview == null
          ? address
          : FutureBuilder(
              future: _preview,
              builder: (context, snapshot) {
                final preview = snapshot.data;
                if (snapshot.hasError) return address;
                if (preview == null) {
                  return const SizedBox(
                    height: 120,
                    child: Center(child: BrandedProgressIndicator(size: 32)),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(preview.title, style: theme.textTheme.titleLarge),
                    if (preview.subtitle.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs),
                        child: Text(
                          preview.subtitle,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    if (preview.html.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.md),
                      ClippedContent(
                        maxHeight: 200,
                        child: ContentView(
                          preview.html,
                          theme: ContentTheme.of(context).small,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
    );
  }
}
