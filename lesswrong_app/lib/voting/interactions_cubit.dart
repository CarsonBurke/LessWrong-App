import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';

/// Changes the user has made that lists fetched earlier do not know about.
///
/// A post can be on screen in the feed, in the reader and in a search result
/// at once. Rather than hunt down every copy, each widget overlays these
/// values on the document it was given.
class InteractionsState extends Equatable {
  const InteractionsState({
    this._votes = const {},
    this._bookmarks = const {},
    this._read = const {},
    this._hidden = const {},
    this._reviewVotes = const {},
    this._subscriptions = const {},
    this.failure,
  });

  final Map<String, Votes> _votes;
  final Map<String, bool> _bookmarks;
  final Map<String, bool> _read;
  final Map<String, bool> _hidden;
  final Map<String, ReviewVote?> _reviewVotes;
  final Map<Subscription, bool> _subscriptions;

  /// The most recent change that could not be saved, for a one-off message.
  final InteractionFailure? failure;

  Votes votesOf(String id, Votes original) => _votes[id] ?? original;
  bool isBookmarked(String id, {required bool original}) =>
      _bookmarks[id] ?? original;
  bool isRead(String id, {required bool original}) => _read[id] ?? original;
  bool isHidden(String id) => _hidden[id] ?? false;
  ReviewVote? reviewVoteOf(String id, ReviewVote? original) =>
      _reviewVotes[id] ?? original;

  /// `null` if the user never decided.
  bool? subscriptionOf(Subscription subscription, {bool? original}) =>
      _subscriptions[subscription] ?? original;

  InteractionsState _copy({
    Map<String, Votes>? votes,
    Map<String, bool>? bookmarks,
    Map<String, bool>? read,
    Map<String, bool>? hidden,
    Map<String, ReviewVote?>? reviewVotes,
    Map<Subscription, bool>? subscriptions,
    InteractionFailure? failure,
  }) => InteractionsState(
    votes: votes ?? _votes,
    bookmarks: bookmarks ?? _bookmarks,
    read: read ?? _read,
    hidden: hidden ?? _hidden,
    reviewVotes: reviewVotes ?? _reviewVotes,
    subscriptions: subscriptions ?? _subscriptions,
    failure: failure,
  );

  @override
  List<Object?> get props => [
    _votes,
    _bookmarks,
    _read,
    _hidden,
    _reviewVotes,
    _subscriptions,
    failure,
  ];
}

/// Compared by identity, so that the same error twice is two messages.
class InteractionFailure {
  const InteractionFailure(this.error);

  final ApiException error;
}

/// Applies votes, reactions, bookmarks and the like optimistically.
class InteractionsCubit extends Cubit<InteractionsState> {
  InteractionsCubit(this._votes, this._posts, this._subscriptions)
    : super(const InteractionsState());

  /// Taps in quick succession, such as adjusting a vote or picking several
  /// reactions, are sent as one request once the user pauses.
  static const _settleTime = Duration(milliseconds: 500);

  final VotesRepository _votes;
  final PostsRepository _posts;
  final SubscriptionsRepository _subscriptions;
  final Map<String, _PendingVote> _pending = {};
  final Map<String, _PendingChange<Object?>> _changes = {};

  /// Shows [updated] now and sends it shortly. [original] is the state to fall
  /// back to if the server refuses.
  void setVotes(
    DocumentKind kind,
    String id, {
    required Votes original,
    required Votes updated,
    required UserBrief user,
  }) {
    final pending = _pending.putIfAbsent(
      id,
      () => _PendingVote(kind, state.votesOf(id, original)),
    );
    emit(state._copy(votes: {...state._votes, id: updated}));
    pending
      ..latest = updated
      ..userId = user.id
      ..timer?.cancel()
      ..timer = Timer(_settleTime, () => unawaited(_send(id, pending)));
  }

  Future<void> _send(String id, _PendingVote pending) async {
    // Requests for one document go one at a time, so that the last to arrive
    // is also the last that was wanted.
    if (pending.isSending) return;
    pending.isSending = true;
    Votes sent;
    ApiException? failure;
    do {
      sent = pending.latest;
      failure = null;
      try {
        pending.confirmed = await _votes.vote(
          pending.kind,
          id,
          vote: sent.mine,
          extendedVote: sent.extendedVoteFor(pending.userId),
        );
      } on ApiException catch (error) {
        failure = error;
      }
      // Somebody else is signed in by now.
      if (_pending[id] != pending) return;
    } while (pending.latest != sent && !pending.isSettling);
    pending.isSending = false;
    if (isClosed || pending.isSettling) return;
    _pending.remove(id);
    emit(
      state._copy(
        votes: {...state._votes, id: pending.confirmed},
        failure: failure == null ? null : InteractionFailure(failure),
      ),
    );
  }

  /// Drops what the user did to a document's votes here, because a newer
  /// version of it has arrived.
  void forgetVotes(String id) {
    _pending.remove(id)?.timer?.cancel();
    emit(state._copy(votes: {...state._votes}..remove(id)));
  }

  Future<void> setBookmarked(
    DocumentKind kind,
    String id, {
    required bool isBookmarked,
  }) => _change(
    'bookmark/$id',
    apply: (value) => state._copy(bookmarks: {...state._bookmarks, id: value}),
    from: !isBookmarked,
    to: isBookmarked,
    save: (value) => _votes.setBookmarked(kind, id, isBookmarked: value),
  );

  Future<void> setHidden(String postId, {required bool isHidden}) => _change(
    'hidden/$postId',
    apply: (value) => state._copy(hidden: {...state._hidden, postId: value}),
    from: !isHidden,
    to: isHidden,
    save: (value) => _posts.setHidden(postId, isHidden: value),
  );

  Future<void> setSubscribed(
    Subscription subscription, {
    required bool isSubscribed,
  }) => _change(
    'subscription/${subscription.kind.name}/${subscription.documentId}',
    apply: (value) => state._copy(
      subscriptions: {...state._subscriptions, subscription: value},
    ),
    from: !isSubscribed,
    to: isSubscribed,
    save: (value) => _subscriptions.set(subscription, isOn: value),
  );

  /// Judges a post in the annual review of [year], where the user's vote was
  /// [original] when it was loaded.
  Future<void> setReviewVote(
    String postId,
    ReviewVote vote, {
    required ReviewVote? original,
    required int year,
  }) => _change<ReviewVote?>(
    'review/$postId',
    apply: (value) =>
        state._copy(reviewVotes: {...state._reviewVotes, postId: value}),
    from: state.reviewVoteOf(postId, original),
    to: vote,
    save: (value) async {
      // There is no taking a vote back, only making it neutral.
      if (value != null) await _votes.voteInReview(postId, value, year: year);
    },
  );

  /// Marks a post read. [sync] is false when signed out, where the mark only
  /// lives in this session and the device's reading history.
  Future<void> setRead(
    String postId, {
    required bool isRead,
    required bool sync,
  }) async {
    emit(state._copy(read: {...state._read, postId: isRead}));
    if (!sync) return;
    try {
      await _posts.markRead(postId, isRead: isRead);
    } on ApiException {
      // Not worth interrupting anyone for.
    }
  }

  /// Forgets everything, because a different account is now in use.
  void reset() {
    for (final pending in _pending.values) {
      pending.timer?.cancel();
    }
    _pending.clear();
    _changes.clear();
    emit(const InteractionsState());
  }

  /// Changes something other than a vote. As with those, only one request for
  /// it is under way at a time, and the last tap wins.
  Future<void> _change<T>(
    String key, {
    required InteractionsState Function(T value) apply,
    required T from,
    required T to,
    required Future<void> Function(T value) save,
  }) async {
    emit(apply(to));
    if (_changes[key] case final _PendingChange<T> underWay) {
      underWay.latest = to;
      return;
    }
    final change = _changes[key] = _PendingChange<T>(
      confirmed: from,
      latest: to,
    );
    while (change.latest != change.confirmed) {
      final sent = change.latest;
      try {
        await save(sent);
        change.confirmed = sent;
      } on ApiException catch (error) {
        // Somebody else is signed in by now.
        if (isClosed || _changes[key] != change) return;
        emit(
          apply(change.confirmed)._copy(failure: InteractionFailure(error)),
        );
        break;
      }
      if (isClosed || _changes[key] != change) return;
    }
    _changes.remove(key);
  }

  @override
  Future<void> close() async {
    // Leaving should not lose a vote that is still settling.
    final unsent = _pending.entries
        .where((entry) => entry.value.isSettling)
        .toList();
    for (final MapEntry(key: id, value: pending) in unsent) {
      pending.timer!.cancel();
      unawaited(_send(id, pending));
    }
    return super.close();
  }
}

class _PendingVote {
  _PendingVote(this.kind, this.confirmed) : latest = confirmed;

  final DocumentKind kind;

  /// The last state the server is known to hold.
  Votes confirmed;
  Votes latest;
  String userId = '';
  bool isSending = false;
  Timer? timer;

  /// Whether the user may not be done changing it.
  bool get isSettling => timer?.isActive ?? false;
}

class _PendingChange<T> {
  _PendingChange({required this.confirmed, required this.latest});

  /// The last state the server is known to hold.
  T confirmed;
  T latest;
}
