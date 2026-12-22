import 'package:lesswrong_app/comment/widgets/comment_card.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Posts and comments bookmarked on the user's account.
class BookmarksPage extends StatelessWidget {
  const BookmarksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.bookmarks),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.posts),
              Tab(text: l10n.commentsTitle),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            KeptAlive(
              child: PagedProvider(
                create: () => PagedCubit(
                  firstPage: getIt<PostsRepository>().watchBookmarked,
                  nextPage: (offset, limit) => getIt<PostsRepository>()
                      .fetchBookmarked(offset: offset, limit: limit),
                  idOf: (post) => post.id,
                ),
                child: PagedView<Post>(
                  emptyIcon: Icons.bookmark_border_rounded,
                  emptyTitle: l10n.bookmarksEmpty,
                  emptyMessage: l10n.bookmarksEmptyHint,
                  itemBuilder: (_, post) =>
                      PostTile(post, key: ValueKey(post.id)),
                ),
              ),
            ),
            KeptAlive(
              child: PagedProvider(
                create: () => PagedCubit.single(
                  load: getIt<CommentsRepository>().watchBookmarked,
                  idOf: (comment) => comment.id,
                ),
                child: PagedView<Comment>(
                  emptyIcon: Icons.bookmark_border_rounded,
                  emptyTitle: l10n.bookmarksEmpty,
                  emptyMessage: l10n.bookmarksEmptyHint,
                  itemBuilder: (_, comment) =>
                      CommentCard(comment, key: ValueKey(comment.id)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
