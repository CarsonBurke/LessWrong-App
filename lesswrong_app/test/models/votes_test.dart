import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';

void main() {
  const me = UserBrief(id: 'me', displayName: 'Me', slug: 'me', karma: 1200);
  const newcomer = UserBrief(id: 'new', displayName: 'New', slug: 'new');
  final votes = Votes.fromJson(const {
    'baseScore': 10,
    'voteCount': 4,
    'votingSystem': 'namesAttachedReactions',
    'currentUserVote': 'smallUpvote',
    'currentUserExtendedVote': {'agreement': 'bigDownvote'},
    'extendedScore': {
      'approvalVoteCount': 5,
      'agreement': -3,
      'agreementVoteCount': 2,
      'reacts': {
        'agree': [
          {'userId': 'a', 'displayName': 'A', 'reactType': 'created'},
          {
            'userId': 'b',
            'displayName': 'B',
            'reactType': 'disagreed',
            'quotes': ['q'],
          },
        ],
        'typo': [
          {
            'userId': 'me',
            'displayName': 'Me',
            'reactType': 'created',
            'quotes': ['x', 'y'],
          },
        ],
      },
    },
  });

  test('reads both axes and everyone’s reactions', () {
    expect(votes.score, 10);
    expect(votes.voteCount, 5);
    expect(votes.mine, VoteStrength.smallUpvote);
    expect(votes.myAgreement, VoteStrength.bigDownvote);
    expect(votes.hasReactions, isTrue);
    // Nobody stands by the reaction to “q”.
    expect(votes.inlineReactions.keys, ['x', 'y']);
    expect(votes.tally('me'), [(name: 'typo', count: 2, mine: true)]);
  });

  test('a changed vote replaces the old one’s points', () {
    final strong = votes.withVote(VoteStrength.bigUpvote, me);
    expect(strong.score, 10 - 2 + 6);
    expect(strong.voteCount, 5);
    final none = strong.withVote(VoteStrength.neutral, me);
    expect(none.score, 8);
    expect(none.voteCount, 4);
  });

  test('strong votes grow with karma', () {
    int power(int karma) => VoteStrength.bigUpvote.power(karma);
    expect([0, 10, 100, 250, 500, 1000, 2500].map(power), [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
    ]);
    expect(VoteStrength.smallDownvote.power(999), -1);
    expect(VoteStrength.smallDownvote.power(1000), -2);
  });

  test('reacting twice withdraws, and disagreeing replaces', () {
    final reacted = votes.withReaction('agree', newcomer);
    expect(reacted.reactionsBy('new'), hasLength(1));
    expect(
      reacted.withReaction('agree', newcomer).reactionsBy('new'),
      isEmpty,
    );
    final disagreed = reacted.withReaction(
      'agree',
      newcomer,
      stance: ReactionStance.disagreed,
    );
    expect(
      disagreed.reactionsBy('new').single.stance,
      ReactionStance.disagreed,
    );
  });

  test('a vote is sent with everything the user has said so far', () {
    expect(votes.extendedVoteFor('me'), {
      'agreement': 'bigDownvote',
      'reacts': [
        {
          'react': 'typo',
          'vote': 'created',
          'quotes': ['x'],
        },
        {
          'react': 'typo',
          'vote': 'created',
          'quotes': ['y'],
        },
      ],
    });
    expect(const Votes().extendedVoteFor('me'), isNull);
  });
}
