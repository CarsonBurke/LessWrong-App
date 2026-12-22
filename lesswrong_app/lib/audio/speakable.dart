/// Puts written English in a form that every speech engine reads well.
///
/// Engines differ in what they make of marks: some pause at a dash, others say
/// "em dash", and "double quotation mark" at every quote. So nothing is left
/// but words, numbers, and the punctuation that all of them take for a pause.
String speakable(String text) {
  var spoken = text;
  for (final (pattern, replacement) in _rules) {
    spoken = spoken.replaceAllMapped(pattern, replacement);
  }
  return spoken.trim();
}

/// In order: later rules rely on what earlier ones have taken away.
final List<(RegExp, String Function(Match))> _rules = [
  // Abbreviations, whose full stops sound like the end of a sentence.
  (RegExp(r'\be\.\s?g\.,?', caseSensitive: false), (_) => 'for example,'),
  (RegExp(r'\bi\.\s?e\.,?', caseSensitive: false), (_) => 'that is,'),
  (RegExp(r'\bvs?\.(?=\s)'), (_) => 'versus'),
  (RegExp(r'\bcf\.(?=\s)'), (_) => 'compare'),
  (RegExp(r'\band/or\b', caseSensitive: false), (_) => 'and or'),
  (RegExp(r'\bw/\s?o\b'), (_) => 'without'),
  (RegExp(r'\bw/(?=\s)'), (_) => 'with'),

  // Quotation marks. An apostrophe belongs to its word.
  (RegExp(r"(?<=[\p{L}\p{N}])['’ʼ](?=\p{L})", unicode: true), (_) => "'"),
  (
    RegExp(
      r"(?<![\p{L}\p{N}])['‘’`´]+|['‘’`´]+(?![\p{L}\p{N}])",
      unicode: true,
    ),
    (_) => '',
  ),
  (RegExp('["“”„‟«»‹›]+'), (_) => ''),

  // Money: "$1.5 million" is said the other way around.
  (
    RegExp(
      r'([$€£])\s?(\d[\d,]*(?:\.\d+)?)'
      r'(?:\s?(thousand|million|billion|trillion)\b|(bn|[kKmMbBtT])\b)?(\+?)',
    ),
    (match) {
      final unit = switch (match[1]) {
        '€' => 'euros',
        '£' => 'pounds',
        _ => 'dollars',
      };
      final magnitude =
          match[3] ??
          switch (match[4]?.toLowerCase()) {
            'k' => 'thousand',
            'm' => 'million',
            'b' || 'bn' => 'billion',
            't' => 'trillion',
            _ => null,
          };
      final more = match[5]!.isEmpty ? null : 'plus';
      return [match[2], ?magnitude, ?more, unit].join(' ');
    },
  ),

  // Ranges and negative numbers, before other dashes become pauses.
  (RegExp(r'(?<=\d%?)\s?[–—‒]\s?(?=[$€£]?\d)'), (_) => ' to '),
  // Not in a date or a telephone number.
  (
    RegExp(r'(?<=(?<![-\d])\d+)-(?=\d+(?:%|\s|[.,;:!?)]|$))'),
    (_) => ' to ',
  ),
  (RegExp(r'(^|[\s(\[=<>≈,])[-−–](?=\d)'), (match) => '${match[1]}minus '),
  (RegExp(r'\s*(?:[—–―]|--+)\s*|\s+-\s+'), (_) => ', '),

  // Signs that stand for words.
  (RegExp(r'\s*(?:->|=>|→|⟶|⇒)\s*'), (_) => ' to '),
  (RegExp(r'\s*(?:>=|≥|⩾)\s*'), (_) => ' at least '),
  (RegExp(r'\s*(?:<=|≤|⩽)\s*'), (_) => ' at most '),
  (RegExp(r'\s*(?:!=|≠)\s*'), (_) => ' is not '),
  (RegExp(r'\s*=+\s*'), (_) => ' equals '),
  (RegExp(r'\s*≈\s*|~(?=[$€£]?\d)'), (_) => ' about '),
  (RegExp(r'(?<=[\w)])\s*<\s*(?=[\w(])'), (_) => ' less than '),
  (RegExp(r'(?<=[\w)])\s*>\s*(?=[\w(])'), (_) => ' greater than '),
  (RegExp(r'\s*±\s*'), (_) => ' plus or minus '),
  (RegExp(r'(?<=\d)\s?[×✕]\s?(?=\d)'), (_) => ' times '),
  (RegExp('(?<=[0-9])[×x](?![a-zA-Z0-9])'), (_) => ' times'),
  (
    RegExp(r'(?<=\w)\+{1,2}(?=\s|[.,;:!?)]|$)'),
    (match) => ' plus' * match[0]!.length,
  ),
  (RegExp(r'\s+\+\s*|(?<=\d)\+(?=\d)'), (_) => ' plus '),
  (RegExp(r'\s*&\s*'), (_) => ' and '),
  (RegExp(r'\s?%'), (_) => ' percent'),
  (RegExp('°(?=[CF])'), (_) => ' degrees '),
  (RegExp('°'), (_) => ' degrees'),
  (RegExp(r'#(?=\d)'), (_) => 'number '),
  (RegExp(r'(?<=\w)@(?=\w)'), (_) => ' at '),
  (RegExp(r'(?<=[\p{L}])\s?/\s?(?=\p{L})', unicode: true), (_) => ' or '),

  // An ellipsis trails off within a sentence, or at its end.
  (RegExp(r'\s*(?:…|\.{3,}|\. \. \.)\s*$'), (_) => '.'),
  (RegExp(r'\s*(?:…|\.{3,}|\. \. \.)\s*'), (_) => ', '),

  // What was said in brackets is set apart by pauses.
  (RegExp(r'\s*[()\[\]{}⟨⟩]+\s*'), (_) => ', '),

  // Anything left that is not a word: bullets, asterisks, emoji.
  (
    RegExp(r"[^\p{L}\p{M}\p{N}\s.,;:!?'/-]+", unicode: true),
    (_) => ' ',
  ),

  // The marks that lost what was between them.
  (RegExp(r'\s+(?=[.,;:!?]+(?:\s|$))'), (_) => ''),
  (RegExp('[,;:]+(?=[.,;:!?])'), (_) => ''),
  (RegExp('(?<=[.;:!?]),+'), (_) => ''),
  (RegExp(r'^[\s,;:.]+(?!\d)'), (_) => ''),
  (RegExp(r'[,;]\s*$'), (_) => ''),
  (RegExp(r'\s+'), (_) => ' '),
];
