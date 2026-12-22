import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/view/not_found_page.dart';
import 'package:lesswrong_app/app/view/shell.dart';
import 'package:lesswrong_app/auth/view/sign_in_page.dart';
import 'package:lesswrong_app/auth/view/web_sign_in_page.dart';
import 'package:lesswrong_app/auth/widgets/account_gate.dart';
import 'package:lesswrong_app/comment/view/thread_page.dart';
import 'package:lesswrong_app/compose/view/drafts_page.dart';
import 'package:lesswrong_app/compose/view/post_editor_page.dart';
import 'package:lesswrong_app/discuss/view/discuss_page.dart';
import 'package:lesswrong_app/events/view/events_page.dart';
import 'package:lesswrong_app/events/view/group_page.dart';
import 'package:lesswrong_app/feed/view/archive_page.dart';
import 'package:lesswrong_app/feed/view/feed_page.dart';
import 'package:lesswrong_app/feed/view/home_page.dart';
import 'package:lesswrong_app/inbox/view/conversation_page.dart';
import 'package:lesswrong_app/inbox/view/inbox_page.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/view/best_page.dart';
import 'package:lesswrong_app/library/view/bookmarks_page.dart';
import 'package:lesswrong_app/library/view/collection_page.dart';
import 'package:lesswrong_app/library/view/explore_page.dart';
import 'package:lesswrong_app/library/view/history_page.dart';
import 'package:lesswrong_app/library/view/saved_page.dart';
import 'package:lesswrong_app/library/view/sequence_page.dart';
import 'package:lesswrong_app/library/view/sequences_page.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/navigation/web_page.dart';
import 'package:lesswrong_app/profile/view/profile_page.dart';
import 'package:lesswrong_app/reader/view/reader_page.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/review/view/review_page.dart';
import 'package:lesswrong_app/search/view/search_page.dart';
import 'package:lesswrong_app/settings/view/feed_settings_page.dart';
import 'package:lesswrong_app/settings/view/notification_settings_page.dart';
import 'package:lesswrong_app/settings/view/settings_page.dart';
import 'package:lesswrong_app/subscriptions/view/subscriptions_page.dart';
import 'package:lesswrong_app/topics/view/topic_discussion_page.dart';
import 'package:lesswrong_app/topics/view/topic_page.dart';
import 'package:lesswrong_app/topics/view/topics_page.dart';
import 'package:lesswrong_app/you/view/you_page.dart';
import 'package:material_ui/material_ui.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// The app's pages. Locations are the site's own paths wherever the site has
/// an equivalent; `SiteLinks` maps its other addresses onto these.
GoRouter createRouter() => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/home',
  // The app opens links itself, above the home page rather than instead of it.
  overridePlatformDefaultLocation: true,
  errorBuilder: (_, state) => NotFoundPage(state.uri),
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => AppShell(shell),
      branches: [
        _tab('/home', const HomePage()),
        _tab('/discuss', const DiscussPage()),
        _tab('/explore', const ExplorePage()),
        _tab('/inbox', const InboxPage()),
        _tab('/you', const YouPage()),
      ],
    ),
    GoRoute(
      path: '/posts/by-slug/:slug',
      builder: (_, state) => ReaderPage.bySlug(state.pathParameters['slug']!),
    ),
    GoRoute(
      path: '/posts/legacy/:id',
      builder: (_, state) => ReaderPage.byLegacyId(state.pathParameters['id']!),
    ),
    for (final path in ['/posts/:id', '/posts/:id/:slug', '/s/:sequence/p/:id'])
      GoRoute(
        path: path,
        builder: (_, state) => ReaderPage(
          state.pathParameters['id']!,
          sequenceId: state.pathParameters['sequence'],
          commentId: state.uri.queryParameters['commentId'],
          section: state.uri.hasFragment ? state.uri.fragment : null,
          preview: state.extra as Post?,
        ),
      ),
    GoRoute(
      path: '/comments/:id',
      builder: (_, state) => ThreadPage(state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/search',
      builder: (_, state) => SearchPage(
        initialQuery: state.uri.queryParameters['query'] ?? '',
        initialIndex: SearchIndex.values
            .asNameMap()[state.uri.queryParameters['in']],
      ),
    ),
    GoRoute(path: '/topics', builder: (_, _) => const TopicsPage()),
    GoRoute(
      path: '/w/:slug',
      builder: (_, state) => TopicPage(
        state.pathParameters['slug']!,
        lens: state.uri.queryParameters['lens'],
      ),
    ),
    GoRoute(
      path: '/w/:slug/discussion',
      builder: (_, state) => TopicDiscussionPage(
        state.pathParameters['slug']!,
        commentId: state.uri.queryParameters['commentId'],
      ),
    ),
    GoRoute(
      path: '/s/:id',
      builder: (_, state) => SequencePage(state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/sequences/community',
      builder: (_, _) => const SequencesPage(),
    ),
    GoRoute(
      path: '/collections/:slug',
      builder: (_, state) => CollectionPage(state.pathParameters['slug']!),
    ),
    GoRoute(
      path: '/review',
      redirect: (_, state) => state.uri.path == '/review'
          ? AnnualReview.latest(DateTime.now()).location
          : null,
      routes: [
        GoRoute(
          path: r':year(\d{4})',
          // Reviews that are yet to start have nothing to show.
          redirect: (_, state) {
            final latest = AnnualReview.latest(DateTime.now());
            final year = int.parse(state.pathParameters['year']!);
            return year > latest.year ? latest.location : null;
          },
          builder: (_, state) => ReviewPage(
            AnnualReview(int.parse(state.pathParameters['year']!)),
          ),
        ),
      ],
    ),
    GoRoute(path: '/best', builder: (_, _) => const BestPage()),
    GoRoute(path: '/archive', builder: (_, _) => const ArchivePage()),
    GoRoute(
      path: '/questions',
      builder: (context, _) => FeedPage(
        title: context.l10n.exploreQuestions,
        feed: const PostFeed.questions(),
      ),
    ),
    GoRoute(path: '/events', builder: (_, _) => const EventsPage()),
    GoRoute(
      path: '/groups/:id',
      builder: (_, state) => GroupPage(state.pathParameters['id']!),
    ),
    GoRoute(
      path: '/inbox/:id',
      builder: (_, state) =>
          AccountGate(ConversationPage(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/users/:slug',
      builder: (_, state) => ProfilePage(state.pathParameters['slug']!),
    ),
    GoRoute(
      path: '/bookmarks',
      builder: (_, _) => const AccountGate(BookmarksPage()),
    ),
    GoRoute(path: '/saved', builder: (_, _) => const SavedPage()),
    GoRoute(path: '/history', builder: (_, _) => const HistoryPage()),
    GoRoute(
      path: '/drafts',
      builder: (_, _) => const AccountGate(DraftsPage()),
    ),
    GoRoute(
      path: '/compose/post',
      builder: (_, state) => PostEditorPage(
        postId: state.uri.queryParameters['id'],
        draftId: state.uri.queryParameters['draft'],
      ),
    ),
    GoRoute(path: '/settings', builder: (_, _) => const SettingsPage()),
    GoRoute(
      path: '/settings/feed',
      builder: (_, _) => const FeedSettingsPage(),
    ),
    GoRoute(
      path: '/settings/notifications',
      builder: (_, _) => const AccountGate(NotificationSettingsPage()),
    ),
    GoRoute(
      path: '/settings/subscriptions',
      builder: (_, _) => const AccountGate(SubscriptionsPage()),
    ),
    GoRoute(path: '/sign-in', builder: (_, _) => const SignInPage()),
    GoRoute(path: '/sign-in/web', builder: (_, _) => const WebSignInPage()),
    GoRoute(
      path: '/web',
      // The page shows the site signed in, so it shows nothing but the site.
      redirect: (_, state) => SiteLinks.isSite(_pageOf(state)) ? null : '/home',
      builder: (_, state) => WebPage(_pageOf(state)),
    ),
  ],
);

Uri _pageOf(GoRouterState state) =>
    Uri.tryParse(state.uri.queryParameters['url'] ?? '') ?? Uri();

StatefulShellBranch _tab(String path, Widget page) => StatefulShellBranch(
  routes: [
    GoRoute(
      path: path,
      pageBuilder: (_, state) =>
          NoTransitionPage(key: state.pageKey, child: page),
    ),
  ],
);
