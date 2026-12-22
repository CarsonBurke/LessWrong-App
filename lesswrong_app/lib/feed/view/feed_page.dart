import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// One list of posts and nothing else.
class FeedPage extends StatelessWidget {
  const FeedPage({
    required this.title,
    required this.feed,
    this.emptyTitle,
    this.emptyMessage,
    super.key,
  });

  final String title;
  final PostFeed feed;
  final String? emptyTitle;
  final String? emptyMessage;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: PagedProvider(
      create: () => pagedFeed(feed),
      child: PagedView<Post>(
        emptyTitle: emptyTitle,
        emptyMessage: emptyMessage,
        itemBuilder: (_, post) => PostTile(post, key: ValueKey(post.id)),
      ),
    ),
  );
}
