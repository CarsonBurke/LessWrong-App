import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/user.dart';

/// One position on either voting axis. The names are the wire format.
enum VoteStrength {
  bigDownvote,
  smallDownvote,
  neutral,
  smallUpvote,
  bigUpvote;

  static VoteStrength parse(Object? value) =>
      VoteStrength.values.asNameMap()[value] ?? VoteStrength.neutral;

  bool get isUp => this == smallUpvote || this == bigUpvote;
  bool get isDown => this == smallDownvote || this == bigDownvote;
  bool get isStrong => this == bigUpvote || this == bigDownvote;
  bool get isNeutral => this == neutral;

  /// How many points this vote is worth when cast by someone with [karma].
  int power(int karma) => switch (this) {
    bigDownvote => -_strongPower(karma),
    smallDownvote => -_weakPower(karma),
    neutral => 0,
    smallUpvote => _weakPower(karma),
    bigUpvote => _strongPower(karma),
  };

  static int _weakPower(int karma) => karma >= 1000 ? 2 : 1;

  /// Karma needed for each additional point of strong-vote power, from two
  /// points upwards.
  static const _strongThresholds = [
    10, 100, 250, 500, 1000, 2500, 5000, 10000, 25000, 50000, //
    75000, 100000, 175000, 250000, 500000,
  ];

  static int _strongPower(int karma) =>
      1 + _strongThresholds.where((threshold) => karma >= threshold).length;
}

/// How someone engaged with a reaction.
enum ReactionStance {
  created,
  seconded,
  disagreed;

  static ReactionStance parse(Object? value) =>
      ReactionStance.values.asNameMap()[value] ?? ReactionStance.created;
}

/// One person's use of one reaction, optionally anchored to a quote.
class Reaction extends Equatable {
  const Reaction({
    required this.name,
    required this.userId,
    required this.displayName,
    this.stance = ReactionStance.created,
    this.quote,
  });

  final String name;
  final String userId;
  final String displayName;
  final ReactionStance stance;
  final String? quote;

  @override
  List<Object?> get props => [name, userId, displayName, stance, quote];
}

/// Net tally of a single reaction type.
typedef ReactionTally = ({String name, int count, bool mine});

/// The complete voting state of a post, comment, message or tag: scores on
/// both axes, everybody's reactions, and the current user's own vote.
class Votes extends Equatable {
  const Votes({
    this.score = 0,
    this.voteCount = 0,
    this.agreement = 0,
    this.agreementCount = 0,
    this.reactions = const [],
    this.mine = VoteStrength.neutral,
    this.myAgreement = VoteStrength.neutral,
    this.hasAgreementAxis = false,
    this.hasReactions = false,
  });

  /// Reads the voting fields of any votable document.
  factory Votes.fromJson(Json json) {
    final extended = json.object('extendedScore');
    final myExtended = json.object('currentUserExtendedVote');
    final system = json.string('votingSystem');
    return Votes(
      score: json.integer('baseScore'),
      voteCount:
          extended?.integerOrNull('approvalVoteCount') ??
          json.integer('voteCount'),
      agreement: extended?.integer('agreement') ?? 0,
      agreementCount: extended?.integer('agreementVoteCount') ?? 0,
      reactions: _parseReactions(extended?.object('reacts')),
      mine: VoteStrength.parse(json['currentUserVote']),
      myAgreement: VoteStrength.parse(myExtended?['agreement']),
      hasAgreementAxis:
          system == 'twoAxis' || system == 'namesAttachedReactions',
      hasReactions: system == 'namesAttachedReactions',
    );
  }

  static List<Reaction> _parseReactions(Json? reacts) => [
    if (reacts != null)
      for (final name in reacts.keys)
        for (final entry in reacts.objects(name))
          // An entry with several quotes stands for one reaction on each.
          for (final quote
              in entry.strings('quotes').isEmpty
                  ? const <String?>[null]
                  : entry.strings('quotes'))
            Reaction(
              name: name,
              userId: entry.string('userId'),
              displayName: entry.string('displayName'),
              stance: ReactionStance.parse(entry['reactType']),
              quote: quote,
            ),
  ];

  /// Fields to request wherever voting is shown.
  static const fields = '''
baseScore voteCount extendedScore currentUserVote currentUserExtendedVote
''';

  final int score;
  final int voteCount;
  final int agreement;
  final int agreementCount;
  final List<Reaction> reactions;
  final VoteStrength mine;
  final VoteStrength myAgreement;
  final bool hasAgreementAxis;
  final bool hasReactions;

  /// Reactions worth showing, most popular first. A reaction that has been
  /// voted down to zero is hidden, unless [userId] took part in it.
  List<ReactionTally> tally(String? userId) {
    final counts = _countByName(reactions);
    final mine = {
      for (final reaction in reactions)
        if (reaction.userId == userId) reaction.name,
    };
    return [
      for (final MapEntry(key: name, value: count) in counts.entries)
        if (count > 0 || mine.contains(name))
          (name: name, count: count, mine: mine.contains(name)),
    ]..sort((a, b) => b.count.compareTo(a.count));
  }

  /// How many stand by each reaction, less those who object to it.
  static Map<String, int> _countByName(Iterable<Reaction> reactions) {
    final counts = <String, int>{};
    for (final reaction in reactions) {
      final delta = reaction.stance == ReactionStance.disagreed ? -1 : 1;
      counts.update(
        reaction.name,
        (count) => count + delta,
        ifAbsent: () => delta,
      );
    }
    return counts;
  }

  /// Reactions attached to a passage, grouped by that passage. Like on the
  /// site, a passage counts only while more people stand by one of its
  /// reactions than object to it.
  Map<String, List<Reaction>> get inlineReactions {
    final byQuote = <String, List<Reaction>>{};
    for (final reaction in reactions) {
      final quote = reaction.quote;
      if (quote != null) byQuote.putIfAbsent(quote, () => []).add(reaction);
    }
    return byQuote..removeWhere(
      (_, reactions) =>
          _countByName(reactions).values.every((count) => count <= 0),
    );
  }

  List<Reaction> reactionsBy(String userId) =>
      reactions.where((reaction) => reaction.userId == userId).toList();

  /// The state after [user] changes their karma vote to [vote].
  Votes withVote(VoteStrength vote, UserBrief user) => _copy(
    score: score - mine.power(user.karma) + vote.power(user.karma),
    voteCount: voteCount + _presence(vote) - _presence(mine),
    mine: vote,
  );

  /// The state after [user] changes their agreement vote to [vote].
  Votes withAgreement(VoteStrength vote, UserBrief user) => _copy(
    agreement:
        agreement - myAgreement.power(user.karma) + vote.power(user.karma),
    agreementCount: agreementCount + _presence(vote) - _presence(myAgreement),
    myAgreement: vote,
  );

  /// The state after [user] toggles a reaction. Reacting again with the same
  /// stance on the same passage withdraws it.
  Votes withReaction(
    String name,
    UserBrief user, {
    ReactionStance stance = ReactionStance.created,
    String? quote,
  }) {
    bool isSame(Reaction reaction) =>
        reaction.userId == user.id &&
        reaction.name == name &&
        reaction.quote == quote;

    final existing = reactions.where(isSame).firstOrNull;
    final isWithdrawal =
        existing != null &&
        (existing.stance == ReactionStance.disagreed) ==
            (stance == ReactionStance.disagreed);
    return _copy(
      reactions: [
        ...reactions.where((reaction) => !isSame(reaction)),
        if (!isWithdrawal)
          Reaction(
            name: name,
            userId: user.id,
            displayName: user.displayName,
            stance: stance,
            quote: quote,
          ),
      ],
    );
  }

  /// The `extendedVote` argument describing this user's whole vote. The API
  /// replaces the previous vote, so it always carries every axis.
  Json? extendedVoteFor(String userId) {
    if (!hasAgreementAxis) return null;
    return {
      if (!myAgreement.isNeutral) 'agreement': myAgreement.name,
      if (hasReactions)
        'reacts': [
          for (final reaction in reactionsBy(userId))
            {
              'react': reaction.name,
              'vote': reaction.stance.name,
              if (reaction.quote != null) 'quotes': [reaction.quote],
            },
        ],
    };
  }

  static int _presence(VoteStrength vote) => vote.isNeutral ? 0 : 1;

  Votes _copy({
    int? score,
    int? voteCount,
    int? agreement,
    int? agreementCount,
    List<Reaction>? reactions,
    VoteStrength? mine,
    VoteStrength? myAgreement,
  }) => Votes(
    score: score ?? this.score,
    voteCount: voteCount ?? this.voteCount,
    agreement: agreement ?? this.agreement,
    agreementCount: agreementCount ?? this.agreementCount,
    reactions: reactions ?? this.reactions,
    mine: mine ?? this.mine,
    myAgreement: myAgreement ?? this.myAgreement,
    hasAgreementAxis: hasAgreementAxis,
    hasReactions: hasReactions,
  );

  @override
  List<Object?> get props => [
    score,
    voteCount,
    agreement,
    agreementCount,
    reactions,
    mine,
    myAgreement,
    hasAgreementAxis,
    hasReactions,
  ];
}
