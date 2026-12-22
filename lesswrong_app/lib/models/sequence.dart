import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/post.dart';
import 'package:lesswrong_app/models/user.dart';

/// Builds a delivery URL for one of LessWrong's Cloudinary image ids.
String cloudinaryUrl(String id, {required int width, int? height}) {
  final crop = height == null ? 'c_limit' : 'c_fill,h_$height';
  return 'https://res.cloudinary.com/lesswrong-2-0/image/upload/'
      'f_auto,q_auto,$crop,w_$width/$id';
}

/// A sequence as shown on a card.
class SequenceBrief extends Equatable {
  const SequenceBrief({
    required this.id,
    required this.title,
    this.author,
    this.gridImageId,
    this.bannerImageId,
    this.postCount = 0,
    this.readCount = 0,
  });

  factory SequenceBrief.fromJson(Json json) {
    final author = json.object('user');
    return SequenceBrief(
      id: json.stringOrNull('_id') ?? json.string('objectID'),
      title: json.string('title'),
      author: author == null ? null : UserBrief.fromJson(author),
      gridImageId: json.stringOrNull('gridImageId'),
      bannerImageId: json.stringOrNull('bannerImageId'),
      postCount: json.integer('postsCount'),
      readCount: json.integer('readPostsCount'),
    );
  }

  /// Everything `...SequenceBrief` needs in a document.
  static const Set<String> fragments = {UserBrief.fragment, _fragment};

  static const _fragment = '''
fragment SequenceBrief on Sequence {
  _id title gridImageId bannerImageId postsCount readPostsCount
  user { ...UserBrief }
}
''';

  final String id;
  final String title;
  final UserBrief? author;
  final String? gridImageId;
  final String? bannerImageId;
  final int postCount;
  final int readCount;

  String get location => '/s/$id';

  @override
  List<Object?> get props => [
    id,
    title,
    author,
    gridImageId,
    bannerImageId,
    postCount,
    readCount,
  ];
}

/// A titled run of posts within a sequence.
class Chapter extends Equatable {
  const Chapter({this.title = '', this.html = '', this.posts = const []});

  factory Chapter.fromJson(Json json) => Chapter(
    title: json.string('title'),
    html: json.object('contents')?.string('html') ?? '',
    posts: json.objects('posts').map(Post.fromJson).toList(),
  );

  final String title;
  final String html;
  final List<Post> posts;

  @override
  List<Object?> get props => [title, html, posts];
}

/// A sequence opened to its table of contents.
class SequenceDetail extends Equatable {
  const SequenceDetail({
    required this.brief,
    this.html = '',
    this.chapters = const [],
  });

  factory SequenceDetail.fromJson(Json json) => SequenceDetail(
    brief: SequenceBrief.fromJson(json),
    html: json.object('contents')?.string('html') ?? '',
    chapters: json.objects('chapters').map(Chapter.fromJson).toList(),
  );

  final SequenceBrief brief;
  final String html;
  final List<Chapter> chapters;

  Iterable<Post> get posts => chapters.expand((chapter) => chapter.posts);

  @override
  List<Object?> get props => [brief, html, chapters];
}

/// A book within a collection such as Rationality: A-Z.
class Book extends Equatable {
  const Book({
    this.title = '',
    this.subtitle = '',
    this.html = '',
    this.sequences = const [],
    this.posts = const [],
  });

  factory Book.fromJson(Json json) => Book(
    title: json.string('title'),
    subtitle: json.string('subtitle'),
    html: json.object('contents')?.string('html') ?? '',
    sequences: json.objects('sequences').map(SequenceDetail.fromJson).toList(),
    posts: json.objects('posts').map(Post.fromJson).toList(),
  );

  final String title;
  final String subtitle;
  final String html;
  final List<SequenceDetail> sequences;
  final List<Post> posts;

  @override
  List<Object?> get props => [title, subtitle, html, sequences, posts];
}

/// One of the site's canonical collections.
class LibraryCollection extends Equatable {
  const LibraryCollection({
    required this.id,
    required this.title,
    required this.slug,
    this.html = '',
    this.gridImageId,
    this.postCount = 0,
    this.readCount = 0,
    this.books = const [],
  });

  factory LibraryCollection.fromJson(Json json) => LibraryCollection(
    id: json.string('_id'),
    title: json.string('title'),
    slug: json.string('slug'),
    html: json.object('contents')?.string('html') ?? '',
    gridImageId: json.stringOrNull('gridImageId'),
    postCount: json.integer('postsCount'),
    readCount: json.integer('readPostsCount'),
    books: json.objects('books').map(Book.fromJson).toList(),
  );

  final String id;
  final String title;
  final String slug;
  final String html;
  final String? gridImageId;
  final int postCount;
  final int readCount;
  final List<Book> books;

  String get location => '/collections/$slug';

  @override
  List<Object?> get props => [
    id,
    title,
    slug,
    html,
    gridImageId,
    postCount,
    readCount,
    books,
  ];
}
