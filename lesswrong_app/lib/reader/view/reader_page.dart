import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/audio/audio.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/comment/widgets/thread_sliver.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/content/widgets/selection_actions.dart';
import 'package:lesswrong_app/feed/post_actions.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/reader/reading_progress.dart';
import 'package:lesswrong_app/reader/widgets/comments_header.dart';
import 'package:lesswrong_app/reader/widgets/contents_sheet.dart';
import 'package:lesswrong_app/reader/widgets/find_bar.dart';
import 'package:lesswrong_app/reader/widgets/glossary_sheet.dart';
import 'package:lesswrong_app/reader/widgets/reader_bars.dart';
import 'package:lesswrong_app/reader/widgets/reader_footer.dart';
import 'package:lesswrong_app/reader/widgets/reader_header.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/settings/widgets/appearance_sheet.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

/// A post and its discussion.
class ReaderPage extends StatelessWidget {
  const ReaderPage(
    this.postId, {
    this.sequenceId,
    this.commentId,
    this.section,
    this.preview,
    super.key,
  });

  /// Opens a post that is known by its slug alone.
  static Widget bySlug(String slug) => _LookupPage(
    () => getIt<PostsRepository>().fetchPostBySlug(slug),
  );

  /// Opens a post by the id it had on the site's first incarnation.
  static Widget byLegacyId(String id) => _LookupPage(
    () => getIt<PostsRepository>().fetchPostByLegacyId(id),
  );

  final String postId;

  /// The sequence being read through, which decides what comes next.
  final String? sequenceId;

  /// A comment to open at.
  final String? commentId;

  /// The heading to open at, as links name it.
  final String? section;

  /// What the list that led here already knew, shown while the rest loads.
  final Post? preview;

  @override
  Widget build(BuildContext context) {
    final userId = context.watchAccountId();
    return MultiBlocProvider(
      // Permissions, votes and what counts as new all depend on the account.
      key: ValueKey(userId),
      providers: [
        BlocProvider(
          create: (_) {
            final cubit = ResourceCubit(
              () => getIt<PostsRepository>().watchPost(
                postId,
                sequenceId: sequenceId,
              ),
            );
            unawaited(cubit.load());
            return cubit;
          },
        ),
        BlocProvider(
          create: (context) {
            final cubit = CommentThreadCubit(
              () => getIt<CommentsRepository>().watchForPost(postId),
              sort: context.read<SettingsCubit>().state.commentSort,
              focusedId: commentId,
              userId: userId,
            );
            unawaited(cubit.load());
            return cubit;
          },
        ),
      ],
      child: _Reader(
        postId: postId,
        sequenceId: sequenceId,
        commentId: commentId,
        section: section,
        preview: preview,
      ),
    );
  }
}

/// Finds out which post is meant before opening it.
class _LookupPage extends StatefulWidget {
  const _LookupPage(this.fetch);

  final Future<Post> Function() fetch;

  @override
  State<_LookupPage> createState() => _LookupPageState();
}

class _LookupPageState extends State<_LookupPage> {
  late Future<Post> _post = widget.fetch();

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _post,
    builder: (context, snapshot) {
      if (snapshot.data case final post?) {
        return ReaderPage(post.id, preview: post);
      }
      return Scaffold(
        appBar: AppBar(),
        body: switch (snapshot.error) {
          final ApiException error => AppErrorView(
            error: error,
            onRetry: () => setState(() => _post = widget.fetch()),
          ),
          _ => const Center(child: BrandedProgressIndicator()),
        },
      );
    },
  );
}

class _Reader extends StatefulWidget {
  const _Reader({
    required this.postId,
    required this.sequenceId,
    required this.commentId,
    required this.section,
    required this.preview,
  });

  final String postId;
  final String? sequenceId;
  final String? commentId;
  final String? section;
  final Post? preview;

  @override
  State<_Reader> createState() => _ReaderState();
}

class _ReaderState extends State<_Reader> with WidgetsBindingObserver {
  /// Posts longer than this are parsed on another isolate.
  static const _longPost = 80000;

  /// How far one scrolls before the bars go, or come back. Less would have
  /// them flicker under an unsteady finger.
  static const _barTravel = 32.0;

  final _scroll = ScrollController();
  final _blocks = ListController();
  final _comments = ListController();
  final GlobalKey _contentKey = GlobalKey();
  final GlobalKey _commentsKey = GlobalKey();
  final GlobalKey _commentListKey = GlobalKey();

  final ValueNotifier<double> _progress = ValueNotifier(0);
  final ValueNotifier<bool> _areBarsVisible = ValueNotifier(true);
  final ValueNotifier<bool> _isInComments = ValueNotifier(false);
  final ValueNotifier<bool> _isTitleHidden = ValueNotifier(false);

  /// Whether the page keeps up with the voice reading it. Scrolling away ends
  /// that, until the reader asks to be taken back.
  final ValueNotifier<bool> _isFollowing = ValueNotifier(true);

  ContentDocument? _document;
  ContentSearcher? _searcher;
  String? _html;
  Reading? _reading;

  List<ContentHighlight> _terms = const [];
  List<ContentHighlight> _reactions = const [];
  List<ContentHighlight> _spoken = const [];
  List<ContentHighlight> _highlights = const [];

  /// Matches of a search within the post, or `null` when not searching.
  FindResults? _find;

  /// Set until the reader has been taken to where they should start. Loading
  /// happens in stages, and each may move things.
  bool _isPositioning = true;
  bool _hasOpened = false;

  /// Whether the reader jumped to the comments from elsewhere. A look at them
  /// halfway through should not cost one's place in the text, while reading on
  /// until the comments finishes it.
  bool _hasSkippedText = false;

  /// How far the page moved since it last changed direction.
  double _travel = 0;

  /// A touch on the text of the post that may turn out to be a tap.
  PointerDownEvent? _touch;

  /// Lead back to where links within the post were followed from.
  final List<VoidCallback> _returns = [];

  /// How far the reader has scrolled since following the last of those links.
  double _sinceFollowing = 0;

  Post? get _post => context.read<ResourceCubit<PostDetail>>().state.data?.post;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The process may not come back from this.
    if (state == AppLifecycleState.inactive) _savePosition();
  }

  @override
  void deactivate() {
    _savePosition();
    super.deactivate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scroll.dispose();
    _blocks.dispose();
    _comments.dispose();
    _progress.dispose();
    _areBarsVisible.dispose();
    _isInComments.dispose();
    _isTitleHidden.dispose();
    _isFollowing.dispose();
    _lastStepReset?.cancel();
    super.dispose();
  }

  // Loading

  Future<void> _onDetail(PostDetail detail) async {
    if (detail.html != _html) {
      _html = detail.html;
      final document = detail.html.length > _longPost
          ? await ContentParser.parseAsync(detail.html)
          : getIt<ContentCache>().parse(detail.html);
      if (!mounted || detail.html != _html) return;
      setState(() {
        _document = document;
        _searcher = ContentSearcher(document);
        _terms = findGlossaryTerms(_searcher!, detail.glossary);
        _find = null;
      });
    }
    _updateReactions();
    if (!_hasOpened) {
      _hasOpened = true;
      await _open(detail);
    }
    _position();
  }

  /// Records the visit, here and on the site.
  Future<void> _open(PostDetail detail) async {
    final post = detail.post;
    final isSignedIn = context.account != null;
    unawaited(
      context.read<InteractionsCubit>().setRead(
        post.id,
        isRead: true,
        sync: isSignedIn,
      ),
    );
    if (isSignedIn) {
      unawaited(_tellSite(post.id));
    }
    final reading = await getIt<ReadingStore>().open(post);
    if (!mounted) return;
    _reading = reading;
    context.read<CommentThreadCubit>().markNewSince(
      reading.previousOpenedAt ?? post.lastVisitedAt,
    );
  }

  Future<void> _tellSite(String postId) async {
    try {
      await getIt<PostsRepository>().markCommentsRead(postId);
      if (widget.sequenceId case final sequenceId?) {
        await getIt<LibraryRepository>().updateContinueReading(
          sequenceId,
          postId,
        );
      }
    } on ApiException {
      // Bookkeeping. Nothing the reader needs to know about.
    }
  }

  // Position

  /// Goes to the linked comment, or to where reading stopped last time.
  void _position() {
    if (!_isPositioning || _document == null || _reading == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_isPositioning || !_scroll.hasClients) return;
      if (widget.commentId case final commentId?) {
        final thread = context.read<CommentThreadCubit>();
        if (thread.state.indexOf(commentId) < 0) {
          thread.reveal(commentId);
          if (thread.state.indexOf(commentId) < 0) return;
        }
        _revealComment(commentId);
        // Until then, what loads above may still push the comment away.
        _isPositioning =
            thread.state.isLoading ||
            context.read<ResourceCubit<PostDetail>>().state.isLoading;
        return;
      }
      _isPositioning = false;
      if (widget.section case final section?) {
        if (_goToSection(section)) return;
      }
      final reading = _reading!;
      if (!reading.isInProgress ||
          reading.position.block >= _document!.blocks.length) {
        return;
      }
      _jumpToBlock(
        reading.position.block,
        within: reading.position.alignment,
      );
      context.showMessage(
        context.l10n.readerResumed,
        action: SnackBarAction(
          label: context.l10n.readerStartOver,
          onPressed: () => _scroll.jumpTo(0),
        ),
      );
    });
  }

  void _savePosition() {
    final post = _post;
    if (post == null || _reading == null) return;
    if (_isPositioning || _hasSkippedText) return;
    final document = _document;
    final top = _contentTop;
    if (document == null || top == null || !_blocks.isAttached) return;
    // What is behind the bar is not being read.
    final barHeight = _areBarsVisible.value ? kToolbarHeight : 0.0;
    final start = _placeAt(barHeight - top, document);
    final end = _placeAt(_scroll.position.viewportDimension - top, document);
    unawaited(
      getIt<ReadingStore>().savePosition(
        post.id,
        ReadingPosition(
          block: start.block,
          alignment: start.within,
          fraction: document.fractionRead(from: start, to: end),
        ),
      ),
    );
  }

  /// Where the text begins, from the top of the page.
  double? get _contentTop {
    final constraints = _contentSliver?.constraints;
    if (constraints == null) return null;
    return constraints.scrollOffset > 0
        ? -constraints.scrollOffset
        : constraints.precedingScrollExtent - _scroll.offset;
  }

  /// The block that is [offset] below the start of the text, and how much of
  /// it lies above there.
  PlaceInText _placeAt(double offset, ContentDocument document) {
    if (offset <= 0) return (block: 0, within: 0);
    var top = 0.0;
    for (var block = 0; block < document.blocks.length; block++) {
      final (extent, _) = _blocks.extentForIndex(block);
      if (top + extent > offset) {
        return (block: block, within: (offset - top) / extent);
      }
      top += extent;
    }
    return (block: document.blocks.length, within: 0);
  }

  RenderSliver? get _contentSliver => _laidOutSliver(_contentKey);
  RenderSliver? get _commentsSliver => _laidOutSliver(_commentsKey);

  static RenderSliver? _laidOutSliver(GlobalKey key) {
    final sliver = key.currentContext?.findRenderObject();
    return sliver is RenderSliver && sliver.geometry != null ? sliver : null;
  }

  void _onScroll() {
    final content = _contentSliver;
    if (content == null) return;
    final constraints = content.constraints;
    final length =
        content.geometry!.scrollExtent - constraints.viewportMainAxisExtent;
    _progress.value = length <= 0
        ? 1
        : (constraints.scrollOffset / length).clamp(0, 1);
    _isTitleHidden.value =
        _scroll.offset > constraints.precedingScrollExtent * 0.6;
    final comments = _commentsSliver?.constraints;
    _isInComments.value =
        comments != null &&
        comments.precedingScrollExtent - _scroll.offset <
            comments.viewportMainAxisExtent * 0.5;
  }

  bool _onNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification &&
        notification.dragDetails != null) {
      _isFollowing.value = false;
    }
    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        !_isInComments.value) {
      _hasSkippedText = false;
    }
    if (notification is ScrollUpdateNotification) _onTravel(notification);
    if (notification is ScrollEndNotification) {
      _savePosition();
      if (notification.metrics.extentBefore < kToolbarHeight) {
        _areBarsVisible.value = true;
      }
    }
    return false;
  }

  /// Puts the bars away while the reader reads on. The page also moves by
  /// itself, to follow a link or the voice, which should not.
  void _onTravel(ScrollUpdateNotification notification) {
    final delta = notification.scrollDelta ?? 0;
    if (_scroll.position.userScrollDirection == ScrollDirection.idle) return;
    _sinceFollowing += delta;
    if (_returns.isNotEmpty &&
        _sinceFollowing.abs() > notification.metrics.viewportDimension * 2) {
      // They went there to read on, not just to look something up. Going back
      // now would lose their place rather than find it.
      setState(_returns.clear);
    }
    if (delta.sign != _travel.sign) _travel = 0;
    _travel += delta;
    if (_travel < -_barTravel) {
      _areBarsVisible.value = true;
    } else if (_travel > _barTravel &&
        _find == null &&
        notification.metrics.extentBefore > kToolbarHeight) {
      _areBarsVisible.value = false;
    }
  }

  void _onTouchText(PointerDownEvent event) {
    // A touch also stops the page, which is all it is for then.
    if (!_scroll.position.isScrollingNotifier.value) _touch = event;
  }

  /// Gives back the bars, for a tap on the text.
  void _onRelease(PointerUpEvent event) {
    final touch = _touch;
    _touch = null;
    if (touch == null || touch.pointer != event.pointer) return;
    if ((event.position - touch.position).distance < kTouchSlop &&
        event.timeStamp - touch.timeStamp < kLongPressTimeout) {
      _areBarsVisible.value = true;
    }
  }

  // Moving around

  /// Brings a block to just below the bar, or [margin] below the top of the
  /// page, scrolled by the fraction [within] of its height.
  void _jumpToBlock(
    int block, {
    double within = 0,
    double margin = kToolbarHeight,
  }) {
    if (!_blocks.isAttached) return;
    _isPositioning = false;
    _hasSkippedText = false;
    // The margin is there for them, and one may want to go on from here.
    _areBarsVisible.value = true;
    void jump() => _blocks.jumpToItem(
      index: block,
      scrollController: _scroll,
      alignment: 0,
      rect: Rect.fromLTWH(
        0,
        _blocks.extentForIndex(block).$1 * within - margin,
        1,
        1,
      ),
    );
    jump();
    if (within == 0) return;
    // The block's height was an estimate until now.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _blocks.isAttached) jump();
    });
  }

  /// Brings a comment to just below the bar, or that and [hidden] further.
  void _jumpToComment(String commentId, {double hidden = 0}) {
    final index = context.read<CommentThreadCubit>().state.indexOf(commentId);
    if (index < 0 || !_comments.isAttached) return;
    _leaveText();
    _areBarsVisible.value = true;
    _comments.jumpToItem(
      index: index,
      scrollController: _scroll,
      alignment: 0,
      rect: _belowBar.translate(0, hidden),
    );
  }

  void _leaveText() {
    if (_hasSkippedText || _isInComments.value) return;
    _savePosition();
    _hasSkippedText = true;
  }

  /// Goes to the part of the post that a link's [fragment] names, if there is
  /// such a part.
  bool _goToSection(String fragment) {
    if (fragment == 'comments') {
      _jumpToComments();
      return true;
    }
    final block = _document?.blockAt(fragment);
    if (block == null) return false;
    _jumpToBlock(block);
    return true;
  }

  /// Follows a link within the post, such that Back undoes it.
  bool _follow(bool Function() move) {
    final goBack = _wayBack();
    final hasMoved = move();
    if (hasMoved) {
      _sinceFollowing = 0;
      setState(() => _returns.add(goBack));
    }
    return hasMoved;
  }

  /// Leads back to what is now at the top of the page. That is remembered by
  /// what it is: the distance to it changes as more of the page is laid out.
  VoidCallback _wayBack() {
    final document = _document;
    final top = _contentTop;
    final offset = _scroll.offset;
    if (document != null && top != null && top < kToolbarHeight) {
      final place = _placeAt(kToolbarHeight - top, document);
      if (place.block < document.blocks.length) {
        return () => _jumpToBlock(place.block, within: place.within);
      }
    }
    final entries = context.read<CommentThreadCubit>().state.entries;
    final (index, hidden) = _commentAtTop(entries.length);
    if (index >= 0 && index < entries.length) {
      if (entries[index] case ThreadComment(:final comment)) {
        return () => _jumpToComment(comment.id, hidden: hidden);
      }
    }
    return () => _scroll.jumpTo(
      offset.clamp(0, _scroll.position.maxScrollExtent),
    );
  }

  void _onBack() {
    if (BackClearsSelection.isPending(context)) return;
    if (_find != null) return _stopFind();
    if (_returns.isEmpty) return;
    final goBack = _returns.removeLast();
    _sinceFollowing = 0;
    setState(goBack);
  }

  /// Links to other places in this post move the page, rather than opening the
  /// post again on top of itself.
  bool _goWithin(String href) {
    final uri = Uri.tryParse(href);
    final location = uri == null
        ? null
        : SiteLinks.resolve(ApiConfig.baseUri.resolveUri(uri));
    if (location == null) return false;
    final target = Uri.parse(location);
    final isHere = switch (target.pathSegments) {
      ['posts', final id, ...] ||
      ['s', _, 'p', final id] => id == widget.postId,
      _ => false,
    };
    if (!isHere) return false;
    if (target.queryParameters['commentId'] case final commentId?) {
      context.read<CommentThreadCubit>().reveal(commentId);
      final index = context.read<CommentThreadCubit>().state.indexOf(commentId);
      if (index < 0) return false;
      _revealComment(commentId);
      return true;
    }
    return target.hasFragment && _goToSection(target.fragment);
  }

  /// Extents above are estimates until laid out, so this closes in on the
  /// header rather than trusting the first answer.
  void _jumpToComments([int attempts = 4]) {
    final comments = _commentsSliver;
    if (comments == null) return;
    _leaveText();
    _isPositioning = false;
    final target = (comments.constraints.precedingScrollExtent - kToolbarHeight)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    if ((target - _scroll.offset).abs() < 1) return;
    _scroll.jumpTo(target);
    if (attempts > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpToComments(attempts - 1);
      });
    }
  }

  /// Leaves room for the bar above an item that is scrolled to.
  static const _belowBar = Rect.fromLTWH(0, -kToolbarHeight, 1, 1);

  /// The comment just below the bar, and how much of it is hidden.
  (int, double) _commentAtTop(int count) {
    final list = _laidOutSliver(_commentListKey);
    if (list == null || !_comments.isAttached) return (-1, 0);
    final constraints = list.constraints;
    var top = constraints.scrollOffset > 0
        ? -constraints.scrollOffset
        : constraints.precedingScrollExtent - _scroll.offset;
    if (top > kToolbarHeight + 1) return (-1, 0);
    for (var index = 0; index < count; index++) {
      final bottom = top + _comments.extentForIndex(index).$1;
      if (bottom > kToolbarHeight + 1) return (index, kToolbarHeight - top);
      top = bottom;
    }
    return (count, 0);
  }

  /// Moves to the next or previous thread, or new comment.
  void _step({required bool isForward, bool onlyNew = false}) {
    final entries = context.read<CommentThreadCubit>().state.entries;
    final (current, hidden) = switch (_lastStep) {
      final step? => (step, 0),
      null => _commentAtTop(entries.length),
    };
    bool isTarget(int index) => switch (entries[index]) {
      ThreadComment(:final isNew, :final depth) => onlyNew ? isNew : depth == 0,
      ThreadSection() => false,
    };
    final candidates = isForward
        ? [for (var i = current + 1; i < entries.length; i++) i]
        : [
            // Like a music player, back first returns to the start of the
            // current one.
            for (var i = hidden > 2 ? current : current - 1; i >= 0; i--)
              if (i < entries.length) i,
          ];
    _isPositioning = false;
    final next = candidates.where(isTarget).firstOrNull;
    if (next == null) {
      if (!isForward) _jumpToComments();
      return;
    }
    _comments.animateToItem(
      index: next,
      scrollController: _scroll,
      alignment: 0,
      rect: _belowBar,
      duration: (_) => const Duration(milliseconds: 280),
      curve: (_) => Curves.easeOutCubic,
    );
    _lastStep = next;
    _lastStepReset?.cancel();
    _lastStepReset = Timer(const Duration(seconds: 1), () => _lastStep = null);
  }

  /// Where the last step went, while its animation may still be running.
  int? _lastStep;
  Timer? _lastStepReset;

  // Listening

  void _onListening(BuildContext context, ListeningState state) {
    final sentence = state.isAbout(widget.postId) ? state.voice.sentence : null;
    final flow = sentence?.flow;
    if (_spoken.isEmpty && flow != null) _isFollowing.value = true;
    _spoken = [
      if (flow != null)
        ContentHighlight(
          flow: flow,
          start: sentence!.start,
          end: sentence.end,
          kind: HighlightKind.speech,
        ),
    ];
    _updateHighlights();
    final isOnTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (flow != null && _isFollowing.value && isOnTop) _keepInView(sentence!);
  }

  /// Turns the page once the voice nears the end of it.
  void _keepInView(SpokenSentence sentence) {
    final document = _document;
    final start = _contentTop;
    if (start == null || document == null || !_blocks.isAttached) return;
    if (sentence.block >= document.blocks.length) return;
    var top = start;
    for (var index = 0; index < sentence.block; index++) {
      top += _blocks.extentForIndex(index).$1;
    }
    final (extent, _) = _blocks.extentForIndex(sentence.block);
    final within = _fractionWithin(document, sentence.flow!, sentence.start);
    final viewport = _scroll.position.viewportDimension;
    final position = top + extent * within;
    if (position > kToolbarHeight && position < viewport * 0.72) return;
    _isPositioning = false;
    _blocks.animateToItem(
      index: sentence.block,
      scrollController: _scroll,
      alignment: 0,
      rect: Rect.fromLTWH(0, extent * within - viewport * 0.2, 1, 1),
      duration: (_) => const Duration(milliseconds: 450),
      curve: (_) => Curves.easeInOutCubic,
    );
  }

  void _followVoice() {
    _isFollowing.value = true;
    final sentence = context.read<ListeningCubit>().state.voice.sentence;
    if (sentence?.flow != null) _keepInView(sentence!);
  }

  void _listenFrom(PostDetail detail, {String? quote}) {
    final passage = quote == null
        ? null
        : _searcher?.findQuote(quote, HighlightKind.speech).firstOrNull;
    final visible = _blocks.isAttached ? _blocks.visibleRange?.$1 ?? 0 : 0;
    _isFollowing.value = true;
    unawaited(
      context.read<ListeningCubit>().start(
        detail,
        sequenceId: widget.sequenceId,
        from: (
          block: visible,
          flow: passage?.flow,
          offset: passage?.start ?? 0,
        ),
      ),
    );
  }

  // Highlights

  void _updateReactions() {
    final post = _post;
    final searcher = _searcher;
    if (post == null || searcher == null) return;
    final quotes = context
        .read<InteractionsCubit>()
        .state
        .votesOf(post.id, post.votes)
        .inlineReactions
        .keys;
    _reactions = [
      for (final quote in quotes)
        ...searcher.findQuote(quote, HighlightKind.reaction),
    ];
    _updateHighlights();
  }

  void _updateHighlights() => setState(
    () => _highlights = [
      ..._terms,
      ..._reactions,
      ..._spoken,
      ...?_find?.highlights,
    ],
  );

  void _onHighlightTap(PostDetail detail, ContentHighlight highlight) {
    switch (highlight.kind) {
      case HighlightKind.term:
        unawaited(showGlossaryTerm(context, detail.glossary, highlight.data));
      case HighlightKind.reaction:
        unawaited(
          showReactionDetails(
            context,
            kind: DocumentKind.post,
            id: detail.post.id,
            votes: detail.post.votes,
            quote: highlight.data,
          ),
        );
      case HighlightKind.search ||
          HighlightKind.activeSearch ||
          HighlightKind.speech:
        break;
    }
  }

  // Finding text

  void _startFind() {
    _areBarsVisible.value = true;
    setState(() => _find = const FindResults());
  }

  void _search(String query) {
    final matches = query.trim().length < 2
        ? const <List<ContentHighlight>>[]
        : _searcher?.findAll(query, HighlightKind.search) ?? const [];
    // Start from what is on screen rather than from the top.
    final visible = _blocks.isAttached ? _blocks.visibleRange?.$1 ?? 0 : 0;
    final first = matches.indexWhere(
      (match) => _document!.flows[match.first.flow].block >= visible,
    );
    _show(FindResults(query: query, matches: matches, active: first));
  }

  void _show(FindResults results) {
    final active = results.active < 0 && results.matches.isNotEmpty
        ? 0
        : results.active;
    _find = results.withActive(active);
    _updateHighlights();
    if (active < 0) return;
    final document = _document!;
    final match = results.matches[active].first;
    final block = document.flows[match.flow].block;
    _jumpToBlock(
      block,
      within: _fractionWithin(document, match.flow, match.start),
      margin: _scroll.position.viewportDimension * 0.25,
    );
  }

  /// How far down its block a character lies, from 0 to 1. A block can be a
  /// long list, but its text gives a fair idea.
  static double _fractionWithin(
    ContentDocument document,
    int flowIndex,
    int offset,
  ) {
    final block = document.flows[flowIndex].block;
    var before = offset;
    var total = 1;
    // The flows of a block are next to each other.
    for (
      var index = flowIndex;
      index >= 0 && document.flows[index].block == block;
      index--
    ) {
      final length = document.flows[index].flow.plainText.length;
      total += length;
      if (index < flowIndex) before += length;
    }
    for (
      var index = flowIndex + 1;
      index < document.flows.length && document.flows[index].block == block;
      index++
    ) {
      total += document.flows[index].flow.plainText.length;
    }
    return before / total;
  }

  void _stopFind() {
    _find = null;
    _updateHighlights();
  }

  // Writing

  Future<void> _comment(Post post, {String? quote, bool isAnswer = false}) =>
      _post == null
      ? Future.value()
      : showCommentComposer(
          context,
          ComposeComment(postId: post.id, isAnswer: isAnswer, quote: quote),
        ).then(_showComment);

  void _showComment(Comment? comment) {
    if (comment == null || !mounted) return;
    context.read<CommentThreadCubit>()
      ..put(comment)
      ..reveal(comment.id);
    _revealComment(comment.id);
  }

  /// Scrolls to a comment once the list has caught up with the thread.
  void _revealComment(String commentId) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _jumpToComment(commentId);
      });

  Future<void> _reload() => Future.wait([
    context.read<ResourceCubit<PostDetail>>().load(),
    context.read<CommentThreadCubit>().load(),
  ]);

  void _showMore(PostDetail detail) {
    final l10n = context.l10n;
    final post = detail.post;
    unawaited(
      showActionSheet(
        context,
        actions: [
          SheetAction(
            icon: Icons.find_in_page_outlined,
            label: l10n.readerFind,
            onSelected: _startFind,
          ),
          SheetAction(
            icon: Icons.headphones_outlined,
            label: l10n.listenFromHere,
            onSelected: () => _listenFrom(detail),
          ),
          if (detail.canEdit)
            SheetAction(
              icon: Icons.edit_outlined,
              label: l10n.edit,
              onSelected: () async {
                await context.push('/compose/post?id=${post.id}');
                if (mounted) unawaited(_reload());
              },
            ),
          ...postActions(context, post),
          SheetAction(
            icon: Icons.link_rounded,
            label: l10n.copyLink,
            onSelected: () => copyLink(context, post.location),
          ),
          SheetAction(
            icon: Icons.open_in_new_rounded,
            label: l10n.openInBrowser,
            onSelected: () =>
                openInBrowser(context, ApiConfig.webUrl(post.location)),
          ),
        ],
      ),
    );
  }

  void _showContents(ContentDocument document) => unawaited(
    showContentsSheet(
      context,
      headings: document.headings,
      currentBlock: _blocks.isAttached ? _blocks.visibleRange?.$1 ?? 0 : 0,
      onSelected: _jumpToBlock,
      onComments: _jumpToComments,
    ),
  );

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<ResourceCubit<PostDetail>, ResourceState<PostDetail>>(
        listenWhen: (previous, current) => previous.data != current.data,
        listener: (_, state) {
          if (state.data case final detail?) unawaited(_onDetail(detail));
        },
      ),
      BlocListener<InteractionsCubit, InteractionsState>(
        listenWhen: (previous, current) {
          final post = _post;
          return post != null &&
              previous.votesOf(post.id, post.votes) !=
                  current.votesOf(post.id, post.votes);
        },
        listener: (_, _) => _updateReactions(),
      ),
      BlocListener<CommentThreadCubit, CommentThreadState>(
        listenWhen: (previous, current) =>
            previous.entries.length != current.entries.length ||
            previous.isLoading != current.isLoading,
        listener: (_, _) => _position(),
      ),
      BlocListener<ListeningCubit, ListeningState>(
        listenWhen: (previous, current) =>
            previous.isAbout(widget.postId) != current.isAbout(widget.postId) ||
            (current.isAbout(widget.postId) &&
                previous.voice.sentence != current.voice.sentence),
        listener: _onListening,
      ),
    ],
    child: BlocBuilder<ResourceCubit<PostDetail>, ResourceState<PostDetail>>(
      builder: _buildPage,
    ),
  );

  Widget _buildPage(BuildContext context, ResourceState<PostDetail> state) {
    final detail = state.data;
    final post = detail?.post ?? widget.preview;
    final error = state.error;
    if (post == null || (detail == null && error != null)) {
      return Scaffold(
        appBar: AppBar(),
        body: error == null
            ? const Center(child: BrandedProgressIndicator())
            : AppErrorView(
                error: error,
                onRetry: context.read<ResourceCubit<PostDetail>>().load,
              ),
      );
    }

    final document = detail == null ? null : _document;
    return PopScope(
      canPop: _find == null && _returns.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        // The text goes on behind the bar, which comes and goes.
        extendBody: true,
        bottomNavigationBar: detail == null || _find != null
            ? null
            : ReaderBottomBar(
                post: detail.post,
                isVisible: _areBarsVisible,
                isInComments: _isInComments,
                progress: _progress,
                onComments: _jumpToComments,
                onWrite: () => _comment(detail.post),
                onNext: () => _step(isForward: true),
                onPrevious: () => _step(isForward: false),
                onNextNew: () => _step(isForward: true, onlyNew: true),
              ),
        body: Stack(
          children: [
            // Text never runs under the status bar, so that a line at the top
            // of the page is a line one can read.
            SafeArea(
              bottom: false,
              child: Listener(
                // From here on the reader decides where the page goes.
                onPointerDown: (_) => _isPositioning = false,
                onPointerUp: _onRelease,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _onNotification,
                  child: RefreshView(
                    onRefresh: _reload,
                    child: _scrollView(context, state, post, document),
                  ),
                ),
              ),
            ),
            ReaderTopBar(
              title: post.title,
              isVisible: _areBarsVisible,
              isTitleVisible: _isTitleHidden,
              find: _find == null
                  ? null
                  : FindBar(
                      results: _find!,
                      onChanged: _search,
                      onStep: (step) => _show(_find!.step(step)),
                      onClose: _stopFind,
                    ),
              onContents: document == null || document.headings.isEmpty
                  ? null
                  : () => _showContents(document),
              onAppearance: () => showAppearanceSheet(context),
              onMore: detail == null ? null : () => _showMore(detail),
            ),
            if (_find == null)
              _FollowButton(_isFollowing, widget.postId, _followVoice),
          ],
        ),
      ),
    );
  }

  Widget _scrollView(
    BuildContext context,
    ResourceState<PostDetail> state,
    Post post,
    ContentDocument? document,
  ) {
    final detail = state.data;
    final error = state.error;
    final view = CustomScrollView(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverSteadyBox(
          child: ReadableWidth(
            child: Padding(
              padding: const EdgeInsets.only(top: kToolbarHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null)
                    StaleNotice(
                      error: error,
                      cachedAt: state.cachedAt,
                      onRetry: _reload,
                    ),
                  ReaderHeader(
                    post,
                    detail: detail,
                    document: document,
                    sequenceId: widget.sequenceId,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (document == null)
          const SliverToBoxAdapter(
            child: ReadableWidth(child: _BodySkeleton()),
          )
        else ...[
          SliverReadableWidth(
            sliver: SliverPadding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.readingGutter,
              ),
              sliver: SuperSliverList.builder(
                key: _contentKey,
                listController: _blocks,
                itemCount: document.blocks.length,
                itemBuilder: (context, index) {
                  final block = document.blocks[index];
                  return Padding(
                    padding: EdgeInsets.only(
                      top: index == 0
                          ? 0
                          : spaceBefore(
                              block,
                              ContentTheme.of(context).blockSpacing,
                            ),
                    ),
                    child: Listener(
                      onPointerDown: _onTouchText,
                      child: ContentBlockView(block),
                    ),
                  );
                },
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: ReadableWidth(
              child: SelectionContainer.disabled(
                child: ReaderFooter(
                  detail!,
                  sequenceId: widget.sequenceId,
                  onTopicAdded: context.read<ResourceCubit<PostDetail>>().load,
                  onWriteReview: (review) => showCommentComposer(
                    context,
                    ComposeReview(post, year: review.year),
                  ).then(_showComment),
                ),
              ),
            ),
          ),
        ],
        SliverSteadyBox(
          key: _commentsKey,
          child: ReadableWidth(
            child: SelectionContainer.disabled(
              child: CommentsHeader(
                post: post,
                onWrite: ({required isAnswer}) =>
                    _comment(post, isAnswer: isAnswer),
              ),
            ),
          ),
        ),
        if (document != null)
          ThreadSliver(
            controller: _comments,
            listKey: _commentListKey,
            postAuthorId: post.author?.id,
            canReply: !post.commentsLocked,
            onReveal: _revealComment,
          ),
        SliverToBoxAdapter(
          child: SizedBox(
            height:
                ReaderBottomBar.height +
                MediaQuery.paddingOf(context).bottom +
                AppSpacing.xxl,
          ),
        ),
      ],
    );
    if (document == null || detail == null) return view;
    return SelectionActions(
      onListen: (text) => _listenFrom(detail, quote: text),
      onQuote: post.commentsLocked
          ? null
          : (text) => _comment(post, quote: text),
      onReact: post.votes.hasReactions
          ? (text) => showReactionPicker(
              context,
              kind: DocumentKind.post,
              id: post.id,
              votes: post.votes,
              quote: text,
            )
          : null,
      child: SiteContentScope(
        document: document,
        theme: ContentTheme.of(context),
        highlights: _highlights,
        onHighlightTap: (highlight) => _onHighlightTap(detail, highlight),
        onAnchorTap: (block) => _follow(() {
          _jumpToBlock(block);
          return true;
        }),
        onLinkTap: (href) => _follow(() => _goWithin(href)),
        child: BackClearsSelection(child: view),
      ),
    );
  }
}

/// Leads back to the passage being read aloud.
class _FollowButton extends StatelessWidget {
  const _FollowButton(this.isFollowing, this.postId, this.onPressed);

  final ValueNotifier<bool> isFollowing;
  final String postId;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isSpeaking = context.select<ListeningCubit, bool>(
      (cubit) =>
          cubit.state.isAbout(postId) &&
          cubit.state.voice.isPlaying &&
          cubit.state.voice.sentence?.flow != null,
    );
    return Positioned(
      right: AppSpacing.lg,
      // The padding makes room for the bar.
      bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.md,
      child: ValueListenableBuilder(
        valueListenable: isFollowing,
        builder: (context, following, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 160),
          child: isSpeaking && !following
              ? FloatingActionButton.extended(
                  heroTag: null,
                  icon: const Icon(Icons.my_location_rounded, size: 20),
                  label: Text(context.l10n.listenFollow),
                  onPressed: onPressed,
                )
              : const SizedBox.shrink(),
        ),
      ),
    );
  }
}

class _BodySkeleton extends StatelessWidget {
  const _BodySkeleton();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.readingGutter),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Two paragraphs, with a gap between them.
        for (final width in [1.0, 0.96, 1.0, 0.6, 0.0, 1.0, 0.92, 0.98, 0.4])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm - 1),
            child: SkeletonBar(widthFactor: width, height: 13),
          ),
      ],
    ),
  );
}
