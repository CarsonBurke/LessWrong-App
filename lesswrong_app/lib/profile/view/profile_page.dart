import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/comment/widgets/comment_card.dart';
import 'package:lesswrong_app/compose/markdown_sheet.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/inbox/widgets/people_picker.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/widgets/sequence_tile.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/subscriptions/widgets/follow_button.dart';
import 'package:lesswrong_app/subscriptions/widgets/subscriptions_sheet.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

enum _Section { posts, comments, quickTakes, sequences }

/// Somebody's public profile and everything they have written.
class ProfilePage extends StatefulWidget {
  const ProfilePage(this.slug, {super.key});

  final String slug;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  _Section? _section;
  PostSort _postSort = PostSort.recent;
  bool _topCommentsFirst = false;

  @override
  Widget build(BuildContext context) => ResourceProvider<UserProfile>(
    watch: () => getIt<UsersRepository>().watchProfile(widget.slug),
    child: Builder(
      builder: (context) {
        final l10n = context.l10n;
        final profile = context.watch<ResourceCubit<UserProfile>>().state.data;
        return Scaffold(
          body: ResourceView<UserProfile>(
            header: [
              SliverAppBar(
                pinned: true,
                title: ScrolledTitle(profile?.brief.displayName ?? ''),
                actions: [
                  if (profile != null)
                    IconButton(
                      tooltip: l10n.share,
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => shareLocation(
                        profile.brief.location,
                        title: profile.brief.displayName,
                      ),
                    ),
                ],
              ),
            ],
            builder: (context, profile) {
              final sections = [
                if (profile.postCount > 0) _Section.posts,
                if (profile.commentCount > 0) _Section.comments,
                if (profile.shortformFeedId != null) _Section.quickTakes,
                if (profile.sequenceCount > 0) _Section.sequences,
              ];
              final section = _section ?? sections.firstOrNull;
              return [
                SliverReadableWidth(
                  sliver: SliverToBoxAdapter(child: _Introduction(profile)),
                ),
                if (section == null)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyView(title: l10n.profileEmpty),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: ReadableWidth(
                      child: ChoiceBar(
                        options: sections,
                        selected: section,
                        label: (section) => Text(switch (section) {
                          _Section.posts => l10n.posts,
                          _Section.comments => l10n.commentsTitle,
                          _Section.quickTakes => l10n.discussQuickTakes,
                          _Section.sequences => l10n.exploreSequences,
                        }),
                        onSelected: (section) =>
                            setState(() => _section = section),
                      ),
                    ),
                  ),
                  ..._content(profile, section),
                ],
              ];
            },
          ),
        );
      },
    ),
  );

  List<Widget> _content(UserProfile profile, _Section section) {
    final l10n = context.l10n;
    final id = profile.brief.id;
    return switch (section) {
      _Section.posts => [
        SliverReadableWidth(
          sliver: SliverToBoxAdapter(
            child: FeedSortHeader(
              title: l10n.postCount(profile.postCount),
              options: const [
                PostSort.recent,
                PostSort.top,
                PostSort.oldest,
                PostSort.recentComments,
              ],
              selected: _postSort,
              onSelected: (sort) => setState(() => _postSort = sort),
            ),
          ),
        ),
        FeedSliver<UserProfile>(
          PostFeed.byUser(id, sort: _postSort),
          profileId: id,
        ),
      ],
      _Section.comments => [
        SliverReadableWidth(
          sliver: SliverToBoxAdapter(
            child: _CommentsHeader(
              count: profile.commentCount,
              isTopFirst: _topCommentsFirst,
              onChanged: (isTopFirst) =>
                  setState(() => _topCommentsFirst = isTopFirst),
            ),
          ),
        ),
        _CommentsSliver(id, topFirst: _topCommentsFirst),
      ],
      _Section.quickTakes => [_CommentsSliver(id, quickTakesOnly: true)],
      _Section.sequences => [
        PagedProvider(
          create: () => PagedCubit.single(
            load: () => getIt<LibraryRepository>().watchSequencesByUser(id),
            idOf: (sequence) => sequence.id,
          ),
          child: ReloadsWith<UserProfile, SequenceBrief>(
            child: SliverReadableWidth(
              sliver: PagedSliver<SequenceBrief>(
                hasDividers: false,
                itemBuilder: (_, sequence) => SequenceTile(sequence),
              ),
            ),
          ),
        ),
      ],
    };
  }
}

class _Introduction extends StatelessWidget {
  const _Introduction(this.profile);

  final UserProfile profile;

  Future<void> _editBio(BuildContext context) async {
    final l10n = context.l10n;
    final profiles = context.read<ResourceCubit<UserProfile>>();
    final users = getIt<UsersRepository>();
    final UserBrief(:id, :slug) = profile.brief;
    final isSaved = await showMarkdownSheet(
      context,
      MarkdownSheet(
        title: l10n.profileEditBio,
        action: l10n.save,
        draftKey: DraftKey.bio(slug),
        canBeEmpty: true,
        load: () => users.fetchBioForEditing(id),
        sitePage: ApiConfig.webUrl('/account?tab=settings-profile'),
        send: (markdown) async {
          await users.updateBio(id, markdown);
          return true;
        },
      ),
    );
    if (isSaved ?? false) await profiles.load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final brief = profile.brief;
    final joined = profile.createdAt;
    final isMe = context.watchAccountId() == brief.id;
    final work = [
      profile.jobTitle,
      profile.organization,
    ].where((part) => part.isNotEmpty).join(', ');
    final website = profile.website;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(brief.displayName, style: theme.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Text(
            [
              l10n.postKarma(brief.karma),
              if (profile.afKarma > 0) l10n.profileAfKarma(profile.afKarma),
              if (joined != null)
                l10n.profileJoined(
                  intl.DateFormat.yMMM(l10n.localeName).format(joined),
                ),
            ].join('  ·  '),
            style: theme.textTheme.bodyMedium,
          ),
          if (work.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(work, style: theme.textTheme.bodyMedium),
            ),
          if (profile.isBanned)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text(
                l10n.profileBanned,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          if (isMe) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton.icon(
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(l10n.profileEditBio),
              onPressed: () => _editBio(context),
            ),
          ] else ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                FollowButton(SubscriptionKind.userActivity.to(brief.id)),
                IconButton.outlined(
                  tooltip: l10n.inboxNotifications,
                  icon: const Icon(Icons.notifications_none_rounded),
                  style: IconButton.styleFrom(
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  onPressed: () => showSubscriptionsSheet(context, {
                    brief.displayName: userSubscriptions(l10n, brief),
                  }),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: Text(l10n.message),
                  onPressed: () => openConversationWith(context, brief.id),
                ),
              ],
            ),
          ],
          if (website.isNotEmpty || profile.links.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final (label, url) in [
                  if (website.isNotEmpty) (l10n.profileWebsite, website),
                  for (final link in profile.links.entries)
                    (link.key, link.value),
                ])
                  ActionChip(
                    avatar: const Icon(Icons.link_rounded, size: 16),
                    label: Text(label),
                    onPressed: () => openLink(
                      context,
                      url.contains('://') ? url : 'https://$url',
                    ),
                  ),
              ],
            ),
          ],
          if (profile.bioHtml.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            ExpandableContent(profile.bioHtml),
          ],
        ],
      ),
    );
  }
}

class _CommentsHeader extends StatelessWidget {
  const _CommentsHeader({
    required this.count,
    required this.isTopFirst,
    required this.onChanged,
  });

  final int count;
  final bool isTopFirst;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.sm,
        top: AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.commentsCount(count),
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          SortMenu(
            options: const [false, true],
            selected: isTopFirst,
            label: (isTopFirst) => isTopFirst ? l10n.sortTop : l10n.sortNewest,
            onSelected: onChanged,
          ),
        ],
      ),
    );
  }
}

class _CommentsSliver extends StatelessWidget {
  _CommentsSliver(
    this.userId, {
    this.quickTakesOnly = false,
    this.topFirst = false,
  }) : super(key: ValueKey((userId, quickTakesOnly, topFirst)));

  final String userId;
  final bool quickTakesOnly;
  final bool topFirst;

  @override
  Widget build(BuildContext context) {
    final comments = getIt<CommentsRepository>();
    return PagedProvider(
      create: () => PagedCubit(
        firstPage: (limit) => comments.watchByUser(
          userId,
          quickTakesOnly: quickTakesOnly,
          topFirst: topFirst,
          limit: limit,
        ),
        nextPage: (offset, limit) => comments.fetchByUser(
          userId,
          offset: offset,
          quickTakesOnly: quickTakesOnly,
          topFirst: topFirst,
          limit: limit,
        ),
        idOf: (comment) => comment.id,
      ),
      child: ReloadsWith<UserProfile, Comment>(
        child: SliverReadableWidth(
          sliver: PagedSliver<Comment>(
            emptyIcon: Icons.mode_comment_outlined,
            itemBuilder: (_, comment) => CommentCard(
              comment,
              key: ValueKey(comment.id),
              showPost: !quickTakesOnly,
            ),
          ),
        ),
      ),
    );
  }
}
