@Tags(['backend'])
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';

import 'support/test_database.dart';

/// One person's app.
class _Client {
  _Client._(this.api, this.cached);

  static Future<_Client> signIn(String name, String password) async {
    final api = LessWrongApi();
    final data = await api.mutate(
      r'''
mutation SignIn($login: String, $password: String) {
  login(username: $login, password: $password) { token }
}''',
      variables: {'login': name, 'password': password},
      requiresSignIn: false,
    );
    api.token = data.object('login')!.string('token');
    final client = _Client._(
      api,
      CachedApi(api, DocumentCache(await openTestDatabase())),
    );
    client.user = await client.fetchUser();
    return client;
  }

  final LessWrongApi api;
  final CachedApi cached;
  late CurrentUser user;

  late final posts = PostsRepository(api, cached);
  late final comments = CommentsRepository(api, cached);
  late final tags = TagsRepository(api, cached);
  late final users = UsersRepository(api, cached);
  late final inbox = InboxRepository(api, cached);
  late final votes = VotesRepository(api);
  late final reviews = ReviewRepository(api, cached);
  late final subscriptions = SubscriptionsRepository(api, cached);

  Future<CurrentUser> fetchUser() async => CurrentUser.fromJson(
    (await api.query('{ currentUser { ${CurrentUser.fields} } }')).object(
      'currentUser',
    )!,
  );
}

/// Runs a statement in the site's database, past the site.
Future<String> sql(String statement) async {
  final result = await Process.run('docker', [
    ...['exec', 'lw-app-test-pg', 'psql', '-U', 'postgres'],
    ...['-v', 'ON_ERROR_STOP=1', '-qtAc', statement],
  ]);
  if (result.exitCode != 0) fail('${result.stderr}');
  return (result.stdout as String).trim();
}

Future<T> latest<T>(Stream<Snapshot<T>> stream) async =>
    (await stream.last).data;

/// Does everything the app can do on the site, on a server of our own, and
/// looks at it from another account.
void main() {
  late _Client alice;
  late _Client bob;
  final run = DateTime.now().millisecondsSinceEpoch;

  setUpAll(() async {
    if (!const {'localhost', '127.0.0.1'}.contains(ApiConfig.baseUri.host)) {
      fail('This writes to the site. Point LW_BASE_URL at this machine.');
    }
    alice = await _Client.signIn('alice', 'correct-horse-1');
    bob = await _Client.signIn('bob', 'correct-horse-2');
  });

  Future<Post> publish(_Client author, String title) => author.posts.create(
    PostDraft(title: '$title $run', markdown: 'Text', isDraft: false),
  );

  Future<TagBrief> tag(String name) async {
    final data = await alice.api.mutate(
      r'''
mutation CreateTag($data: CreateTagDataInput!) {
  createTag(data: $data) { data { _id name slug core postCount } }
}''',
      variables: {
        'data': {'name': '$name $run'},
      },
    );
    return TagBrief.fromJson(data.object('createTag')!.object('data')!);
  }

  test('a post goes from draft to edited', () async {
    final topic = await tag('Drafting');
    final empty = PostDraft(title: 'Draft $run', markdown: '*One*');
    final post = await alice.posts.create(empty);
    expect(post.isDraft, isTrue);
    await expectLater(
      latest(bob.posts.watchPost(post.id)),
      throwsA(isA<ApiException>()),
      reason: 'nobody else may see a draft',
    );

    var saved = await alice.posts.fetchForEditing(
      post.id,
      userId: alice.user.id,
    );
    expect(saved.markdown.trim(), '*One*');
    expect(saved.isOwn, isTrue);
    expect(saved.isRichText, isFalse);
    expect(saved.hasPendingText, isFalse);

    // Publishing leaves the text out, since it has not changed.
    final published = saved.copyWith(
      isDraft: false,
      submitToFrontpage: false,
      tags: [topic],
    );
    await alice.posts.update(post.id, published, from: saved);
    var detail = await latest(bob.posts.watchPost(post.id));
    expect(detail.html, contains('<em>One</em>'));
    expect(detail.post.tags.map((tag) => tag.id), contains(topic.id));

    saved = await alice.posts.fetchForEditing(post.id, userId: alice.user.id);
    expect(saved.isDraft, isFalse);
    expect(saved.submitToFrontpage, isFalse);
    expect(saved.tags.map((tag) => tag.id), contains(topic.id));
    await alice.posts.update(
      post.id,
      PostDraft(
        title: 'Edited $run',
        markdown: '**Two**',
        isDraft: false,
        submitToFrontpage: false,
      ),
      from: saved,
    );
    detail = await latest(bob.posts.watchPost(post.id));
    expect(detail.post.title, 'Edited $run');
    expect(detail.html, contains('<strong>Two</strong>'));
    expect(detail.post.tags.map((tag) => tag.id), isNot(contains(topic.id)));
  });

  test('what the site saved while typing is what gets published', () async {
    // The site keeps what is typed as revisions of their own, over a socket.
    // It comes to the same to save twice and make the post forget about it.
    final draft = PostDraft(title: 'Autosaved $run', markdown: 'Older');
    final post = await alice.posts.create(draft);
    final older = await sql(
      '''select contents_latest from "Posts" where _id = '${post.id}' ''',
    );
    await alice.posts.update(
      post.id,
      draft.copyWith(markdown: 'Newer'),
      from: draft,
    );
    await sql(
      '''update "Posts" set contents_latest = '$older' '''
      '''where _id = '${post.id}' ''',
    );
    final saved = await alice.posts.fetchForEditing(
      post.id,
      userId: alice.user.id,
    );
    expect(saved.markdown.trim(), 'Newer');
    expect(saved.hasPendingText, isTrue);
    await alice.posts.update(
      post.id,
      saved.copyWith(isDraft: false),
      from: saved,
    );
    final detail = await latest(bob.posts.watchPost(post.id));
    expect(detail.html, contains('Newer'));
  });

  test('rich text is recognized', () async {
    final post = await publish(alice, 'Rich');
    Future<String> comment(String html) async {
      final data = await alice.api.mutate(
        r'''
mutation CreateComment($data: CreateCommentDataInput!) {
  createComment(data: $data) { data { _id } }
}''',
        variables: {
          'data': {
            'postId': post.id,
            'contents': {
              'originalContents': {'type': 'lexical', 'data': html},
            },
          },
        },
      );
      return data.object('createComment')!.object('data')!.string('_id');
    }

    final simple = await alice.comments.fetchForEditing(
      await comment('<p>Some <strong>bold</strong> text</p>'),
    );
    expect(simple.format, TextFormat.simpleRichText);
    expect(simple.markdown.trim(), 'Some **bold** text');
    final rich = await alice.comments.fetchForEditing(
      await comment(r'<p>Costs $5 or $6 <u>now</u></p>'),
    );
    expect(rich.format, TextFormat.richText);
  });

  test('a link makes it a link post', () async {
    Future<String> category(String id) async => (await alice.api.query(
      r'''
query Category($id: String!) {
  post(selector: { _id: $id }) { result { _id postCategory } }
}''',
      variables: {'id': id},
    )).object('post')!.object('result')!.string('postCategory');

    final draft = PostDraft(
      title: 'Linked $run',
      markdown: 'Text',
      linkUrl: 'https://example.com/$run',
    );
    final post = await alice.posts.create(draft);
    expect(await category(post.id), 'linkpost');
    await alice.posts.update(
      post.id,
      draft.copyWith(linkUrl: ''),
      from: draft,
    );
    expect(await category(post.id), 'post');
  });

  test('a draft can be thrown away', () async {
    final post = await bob.posts.create(
      PostDraft(title: 'Bad idea $run', markdown: 'x'),
    );
    Future<Iterable<String>> drafts() async => (await bob.posts.fetchFeed(
      PostFeed.drafts(bob.user.id),
    )).map((post) => post.id);
    expect(await drafts(), contains(post.id));
    await bob.posts.discardDraft(post.id);
    expect(await drafts(), isNot(contains(post.id)));
  });

  test('comments are written, edited, retracted and deleted', () async {
    final post = await publish(alice, 'Comments');
    final comment = await bob.comments.create(
      markdown: '*First*',
      postId: post.id,
    );
    expect(comment.html, contains('<em>First</em>'));
    final reply = await alice.comments.create(
      markdown: 'Second',
      postId: post.id,
      parentId: comment.id,
    );
    expect(reply.parentId, comment.id);

    final original = await bob.comments.fetchForEditing(comment.id);
    expect(original.markdown.trim(), '*First*');
    expect(original.format, TextFormat.markdown);
    expect(
      (await bob.comments.edit(comment.id, 'Changed')).html,
      contains('Changed'),
    );
    expect(
      (await bob.comments.setRetracted(
        comment.id,
        isRetracted: true,
      )).isRetracted,
      isTrue,
    );
    expect((await alice.comments.delete(reply.id)).isDeleted, isTrue);
    await bob.comments.report(
      link: comment.location,
      description: 'Testing',
      commentId: comment.id,
    );
  });

  test('votes, reactions and bookmarks stick', () async {
    final post = await publish(alice, 'Votes');
    final written = await alice.comments.create(
      markdown: 'Vote on this',
      postId: post.id,
    );
    expect(written.votes.mine, VoteStrength.smallUpvote, reason: 'her own');
    final comment = (await latest(
      bob.comments.watchForPost(post.id),
    )).firstWhere((comment) => comment.id == written.id);
    final user = bob.user.brief;
    final wanted = comment.votes
        .withVote(VoteStrength.smallUpvote, user)
        .withAgreement(VoteStrength.smallDownvote, user)
        .withReaction('insightful', user);
    final votes = await bob.votes.vote(
      DocumentKind.comment,
      comment.id,
      vote: wanted.mine,
      extendedVote: wanted.extendedVoteFor(user.id),
    );
    expect(votes.mine, VoteStrength.smallUpvote);
    expect(votes.myAgreement, VoteStrength.smallDownvote);
    expect(votes.tally(user.id).single.name, 'insightful');
    expect(votes.score, wanted.score, reason: 'as predicted by the app');
    expect(votes.agreement, wanted.agreement);

    await bob.votes.setBookmarked(
      DocumentKind.post,
      post.id,
      isBookmarked: true,
    );
    await bob.votes.setBookmarked(
      DocumentKind.comment,
      comment.id,
      isBookmarked: true,
    );
    expect(
      (await latest(bob.posts.watchBookmarked(10))).map((post) => post.id),
      contains(post.id),
    );
    expect(
      (await latest(bob.comments.watchBookmarked())).map((c) => c.id),
      contains(comment.id),
    );
    await bob.votes.setBookmarked(
      DocumentKind.post,
      post.id,
      isBookmarked: false,
    );
    expect(
      (await latest(bob.posts.watchBookmarked(10))).map((post) => post.id),
      isNot(contains(post.id)),
    );
  });

  test('a reader can add a topic and vote on it', () async {
    final post = await publish(alice, 'Topics');
    final topic = await tag('Tagging');
    final added = await bob.tags.addToPost(topic.id, postId: post.id);
    expect(added.tag.id, topic.id);
    final onPost = await bob.tags.fetchOnPost(post.id);
    expect(onPost.map((tag) => tag.id), contains(added.id));
    final mine = onPost.firstWhere((tag) => tag.id == added.id).votes;
    expect(mine.mine.isUp, isTrue);

    final up = mine.withVote(VoteStrength.neutral, bob.user.brief);
    final votes = await bob.votes.vote(
      DocumentKind.tagRel,
      added.id,
      vote: up.mine,
    );
    expect(votes.score, up.score);
    expect(
      (await bob.tags.fetchOnPost(post.id)).map((tag) => tag.id),
      isNot(contains(added.id)),
      reason: 'nobody thinks it fits any more',
    );
  });

  test('following somebody brings their news', () async {
    final alicesWork = SubscriptionKind.userActivity.to(alice.user.id);
    await bob.subscriptions.set(alicesWork, isOn: true);
    final post = await publish(alice, 'Followed');
    await bob.subscriptions.set(
      SubscriptionKind.postComments.to(post.id),
      isOn: true,
    );
    expect(
      await bob.subscriptions.fetch([
        alicesWork,
        SubscriptionKind.postComments.to(post.id),
        SubscriptionKind.userPosts.to(alice.user.id),
      ], userId: bob.user.id),
      containsPair(alicesWork, true),
    );
    final all = await latest(bob.subscriptions.watchAll(bob.user.id));
    expect(all['Users']!.single.title, 'alice');
    expect(all['Users']!.single.location, '/users/alice');
    expect(
      all['Posts']!.map((followed) => followed.title),
      contains(post.title),
    );

    final feed = await latest(bob.comments.watchFollowing(limit: 50));
    expect(feed.items.map((thread) => thread.post.id), contains(post.id));

    final before = await bob.inbox.fetchUnreadCount();
    await alice.comments.create(markdown: 'News', postId: post.id);
    var count = before;
    for (var i = 0; i < 20 && count == before; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      count = await bob.inbox.fetchUnreadCount();
    }
    expect(count, greaterThan(before));

    await bob.subscriptions.set(alicesWork, isOn: false);
    await bob.subscriptions.set(
      SubscriptionKind.postComments.to(post.id),
      isOn: false,
    );
    expect(
      (await bob.subscriptions.fetch([
        alicesWork,
      ], userId: bob.user.id))[alicesWork],
      isFalse,
    );
    expect(
      (await latest(bob.subscriptions.watchAll(bob.user.id)))['Users'],
      isNull,
    );
  });

  test('messages arrive', () async {
    final id = await alice.inbox.startConversation([
      alice.user.id,
      bob.user.id,
    ]);
    await alice.inbox.sendMessage(id, 'Hello $run');
    final conversation = await latest(bob.inbox.watchConversation(id));
    expect(conversation.messages.last.html, contains('Hello $run'));
    await bob.inbox.markConversationRead(id);
    expect(
      (await latest(bob.inbox.watchConversations(bob.user.id))).first.id,
      id,
      reason: 'latest first',
    );
    final notifications = await latest(
      bob.inbox.watchNotifications(bob.user.id),
    );
    expect(notifications, isNotEmpty);
    await bob.inbox.markNotificationRead(notifications.first.id);
    await bob.inbox.markNotificationsSeen(bob.user.id, DateTime.now());
    await bob.inbox.fetchKarmaReport();
  });

  test('settings and the profile are kept', () async {
    await bob.users.updateBio(bob.user.id, 'About *bob* $run');
    expect(
      (await bob.users.fetchBioForEditing(bob.user.id)).markdown.trim(),
      'About *bob* $run',
    );
    expect(
      (await latest(alice.users.watchProfile('bob'))).bioHtml,
      contains('<em>bob</em>'),
    );
    final topic = await tag('Filtering');
    final filters = FilterSettings(
      topics: [
        TopicFilter(tagId: topic.id, tagName: topic.name, mode: 'Reduced'),
      ],
    );
    await bob.users.updateUser(bob.user.id, {
      'frontpageFilterSettings': filters.toJson(),
    });
    expect(
      FilterSettings.fromJson((await bob.fetchUser()).filterSettings!),
      filters,
    );
    await bob.users.updateUser(bob.user.id, {
      'frontpageFilterSettings': const FilterSettings().toJson(),
    });
  });

  test('reading and hiding are remembered', () async {
    final post = await publish(alice, 'Reading');
    await bob.posts.markRead(post.id, isRead: true);
    expect((await latest(bob.posts.watchPost(post.id))).post.isRead, isTrue);
    expect(
      (await latest(bob.posts.watchReadHistory())).map((post) => post.id),
      contains(post.id),
    );
    await bob.posts.markRead(post.id, isRead: false);
    expect((await latest(bob.posts.watchPost(post.id))).post.isRead, isFalse);
    await bob.posts.markCommentsRead(post.id);
    await bob.posts.setHidden(post.id, isHidden: true);
    expect((await bob.fetchUser()).hiddenPostIds, contains(post.id));
    await bob.posts.setHidden(post.id, isHidden: false);
    expect((await bob.fetchUser()).hiddenPostIds, isNot(contains(post.id)));
  });

  test('quick takes and reviews', () async {
    // One comment every eight seconds is all the site takes from anybody.
    await Future<void>.delayed(const Duration(seconds: 9));
    final take = await bob.comments.create(
      markdown: 'Quick $run',
      isQuickTake: true,
    );
    expect(take.html, contains('Quick $run'));
    final post = await publish(alice, 'Reviewed');
    final review = await alice.comments.create(
      markdown: 'Held up',
      postId: post.id,
      reviewYear: 2025,
    );
    expect(review.reviewYear, 2025);
    // Too young to be under review, but the server only minds the account.
    await alice.votes.voteInReview(
      post.id,
      ReviewVote.important,
      year: 2025,
    );
    expect(
      await alice.reviews.fetchVote(post.id, userId: alice.user.id),
      ReviewVote.important,
    );
  });

  test('signing out ends the session', () async {
    final session = await _Client.signIn('bob', 'correct-horse-2');
    await session.api.signOut(session.api.token!);
    final data = await session.api.query(
      '{ __typename currentUser { _id } }',
    );
    expect(data['currentUser'], isNull);
  });
}
