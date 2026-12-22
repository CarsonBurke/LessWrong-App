/// Where a reaction sits in the picker. [retired] ones are no longer offered,
/// but still appear on older comments.
enum ReactionGroup {
  common,
  feelings,
  reasoning,
  discussion,
  likelihood,
  retired,
}

/// A reaction LessWrong understands.
///
/// [name] is the API identifier. Labels are the site's own vocabulary and are
/// deliberately not translated: they name shared concepts that people refer to
/// in English in every discussion.
class ReactionType {
  const ReactionType(this.name, this.label, this._image, this.group);

  /// Looks up a reaction, making do for one added to the site since this list
  /// was written.
  factory ReactionType.of(String name) =>
      _byName[name] ??
      ReactionType(name, name, 'missing.svg', ReactionGroup.retired);

  final String name;
  final String label;
  final String _image;
  final ReactionGroup group;

  /// The artwork is the site's, so it is fetched from there and cached rather
  /// than shipped with the app.
  Uri get imageUrl =>
      Uri.parse('https://www.lesswrong.com/reactionImages/').resolve(_image);

  bool get isVector => _image.endsWith('.svg');

  static final Map<String, ReactionType> _byName = {
    for (final type in reactionTypes) type.name: type,
  };
}

const List<ReactionType> reactionTypes = [
  ReactionType(
    'agree',
    'Agreed',
    'nounproject/check.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'disagree',
    'Disagree',
    'nounproject/x.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'important',
    'Important',
    'nounproject/exclamation.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'dontUnderstand',
    "I don't understand",
    'nounproject/noun-question-5771604.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'plus',
    'Plus One',
    'nounproject/Plus.png',
    ReactionGroup.common,
  ),
  ReactionType(
    'shrug',
    'Unsure',
    'nounproject/shrug.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'thumbs-up',
    'Thumbs Up',
    'nounproject/noun-thumbs-up-1686284.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'thumbs-down',
    'Thumbs Down',
    'nounproject/noun-thumbs-down-1686285.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'seen',
    'I Saw This',
    'nounproject/eyes.svg',
    ReactionGroup.common,
  ),
  ReactionType(
    'smile',
    'Smile',
    'nounproject/noun-smile-925549.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'laugh',
    'Haha!',
    'nounproject/noun-laughing-761845.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'sad',
    'Sad',
    'nounproject/noun-sad-1152961.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'disappointed',
    'Disappointed',
    'nounproject/noun-sad-5760577.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'confused',
    "I notice I'm confused",
    'confused2.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'thinking',
    'Thinking',
    'nounproject/thinking-nice-eyebrows.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'oops',
    'Oops!',
    'nounproject/Oops!.png',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'surprise',
    'Surprise',
    'nounproject/surprise.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'excitement',
    'Exciting',
    'nounproject/partypopper.svg',
    ReactionGroup.feelings,
  ),
  ReactionType(
    'changemind',
    'Changed My Mind',
    'nounproject/noun-triangle-305128.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'strong-argument',
    'Strong Argument',
    'nounproject/strong-argument2.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'crux',
    "That's a crux",
    'nounproject/branchingpath.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'hitsTheMark',
    'Hits the Mark',
    'nounproject/bullseye.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'clear',
    'Clearly Written',
    'nounproject/noun-clear-sky-1958882.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'concrete',
    'Concrete',
    'nounproject/concrete.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'scout',
    'Scout Mindset',
    'nounproject/binoculars.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'moloch',
    'Moloch',
    'nounproject/moloch-bw-2.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'why',
    'Why? / Citation?',
    'nounproject/noun-brackets-1942334-updated.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'changed-mind-on-point',
    'Changed My Mind\n(on this point)',
    'nounproject/changedmindonpoint.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'weak-argument',
    'Weak Argument',
    'nounproject/weak-argument2.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'notacrux',
    'Not a crux',
    'nounproject/nonbranchingpath2.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'miss',
    'Missed the point',
    'nounproject/inaccurate.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'muddled',
    'Difficult to Parse',
    'nounproject/noun-fog-1028590.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'examples',
    'Examples?',
    'nounproject/shapes.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'soldier',
    'Soldier Mindset',
    'nounproject/noun-soldier-5069240.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'paperclip',
    'Paperclip',
    'nounproject/paperclip.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'resolved',
    'Question Answered',
    'nounproject/resolved.svg',
    ReactionGroup.reasoning,
  ),
  ReactionType(
    'heart',
    'Heart',
    'nounproject/noun-heart-1212629.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'coveredAlready2',
    'Already addressed',
    'nounproject/noun-mail-checkmark-5316519.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'beautiful',
    'Beautiful!',
    'https://res.cloudinary.com/lesswrong-2-0/image/upload/v1758861219/Beautiful_ynilb1.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'goodpoint',
    'Good point!',
    'nounproject/lightbulb.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'strawman',
    'Misunderstands position?',
    'nounproject/noun-misunderstanding-4936548-updated.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'addc',
    'Agree Denotationally, Disagree Connotationally',
    'nounproject/ADDC.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'llm-smell',
    'Smells like LLM',
    'nounproject/llm-smell.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'scholarship',
    'Nice Scholarship!',
    'nounproject/scholarship.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'unnecessarily-combative',
    'Too Combative?',
    'nounproject/swords.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'thanks',
    'Thanks',
    'nounproject/thankyou.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'hat',
    'Bowing Out',
    'nounproject/HatInMotion.png',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'nitpick',
    'Nitpick',
    'nounproject/nitpick.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'offtopic',
    'Seems Offtopic?',
    'nounproject/mapandpin.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'facilitation',
    'Good Facilitation',
    'nounproject/noun-dialog-2172.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'bowels',
    '"I beseech you!"',
    'nounproject/bowels.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'typo',
    'Typo',
    'nounproject/type-text.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'bet',
    "Let's make a bet!",
    'nounproject/bet.svg',
    ReactionGroup.discussion,
  ),
  ReactionType(
    'sneer',
    'Too Sneering?',
    'nounproject/NoSneeringThick.png',
    ReactionGroup.discussion,
  ),
  ReactionType(
    '1percent',
    'Less than 1% likely',
    '1percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '10percent',
    '10% likely',
    '10percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '25percent',
    '~25% likely',
    '25percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '40percent',
    '~40% likely',
    '40percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '50percent',
    '~50% likely',
    '50percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '60percent',
    '~60% likely',
    '60percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '75percent',
    '~75% likely',
    '75percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '90percent',
    '~90% likely',
    '90percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    '99percent',
    '99+% likely',
    '99percent.svg',
    ReactionGroup.likelihood,
  ),
  ReactionType(
    'insightful',
    'Insightful',
    'nounproject/lightbulb.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'support',
    'Support',
    'nounproject/pillar.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'verified',
    "I checked, it's true",
    'nounproject/verified.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'verifiedFalse',
    "I checked, it's False",
    'nounproject/noun-cross-2014310.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'betTrue',
    "I'd bet this is true",
    'nounproject/noun-dice-7011847.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'betFalse',
    "I'd bet this is false",
    'nounproject/noun-dice-7119510.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'roll',
    'Skeptical',
    'nounproject/skeptical.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'yeswhatimean',
    "Yes, that's my position",
    'nounproject/clickingpointinghand.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'elaborate',
    'Elaborate?',
    'nounproject/noun-chat-1459491.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'shakyPremise',
    'Shaky Premise',
    'nounproject/shakypremise.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'locallyInvalid',
    'Locally Invalid',
    'nounproject/negateddoubleturnstile.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'coveredAlready',
    'I already addressed this',
    'nounproject/noun-mail-checkmark-5316519.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'locallyValid',
    'Locally Valid',
    'nounproject/doubleturnstile.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'notPlanningToRespond',
    'Not Planning to Respond',
    'nounproject/door.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'empathy',
    'Empathy',
    'nounproject/noun-heart-1212629.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'prediction',
    "What's your prediction?",
    'nounproject/telescope.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'additionalQuestions',
    'Additional Questions',
    'nounproject/elephant.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'taboo',
    'Taboo those words?',
    'nounproject/noun-cancel-chat-5735669.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'discussedAlready',
    'This has already been discussed',
    'nounproject/history2.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'unnecessarily-harsh',
    'Unnecessarily Harsh',
    'nounproject/cactus.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'handshake',
    'I Agree to This',
    'nounproject/handshake.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'key',
    'Key Insight',
    'nounproject/key.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'scales',
    'Seems Borderline',
    'nounproject/scales.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'obtuse',
    'Obtuse',
    'nounproject/obtuse.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'nonSequitur',
    'Non Sequitur',
    'nounproject/nonsequitur.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'tooManyAssumptions',
    'Too Many Assumptions',
    'nounproject/houseofcards.svg',
    ReactionGroup.retired,
  ),
  ReactionType(
    'timecost',
    'Not worth getting into?',
    'nounproject/timequestion.svg',
    ReactionGroup.retired,
  ),
];
