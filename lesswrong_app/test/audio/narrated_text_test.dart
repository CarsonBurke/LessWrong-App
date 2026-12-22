import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/audio/narrated_text.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/models/models.dart';

/// A block that says exactly what is written.
NarratedBlock _copy(int index, String text) => NarratedBlock(
  documentIndex: index,
  speech: text,
  spans: [
    (speechStart: 0, speechEnd: text.length, sourceStart: 0, isAtomic: false),
  ],
);

/// As if every word took a second, starting at [from].
BlockTiming _timing(int block, NarratedBlock spoken, {int from = 0}) {
  final words = [
    for (final span in spoken.spans)
      if (span.isAtomic)
        span.sourceStart
      else
        for (final match in RegExp(r'\S+').allMatches(
          spoken.speech.substring(span.speechStart, span.speechEnd),
        ))
          span.sourceStart + match.start,
  ];
  return BlockTiming(
    block: block,
    start: from * 1000,
    end: (from + words.length) * 1000,
    words: [
      for (final (index, source) in words.indexed)
        (start: (from + index) * 1000, source: source),
    ],
  );
}

void main() {
  NarratedText match(String html, List<NarratedBlock> blocks) => NarratedText(
    NarrationScript(
      id: 's',
      blocks: blocks,
      parts: [
        for (var index = 0; index < blocks.length; index++)
          NarrationPart(
            id: '$index',
            startBlock: index,
            endBlock: index + 1,
            characters: 10,
          ),
      ],
    ),
    ContentParser.parse(html),
  );

  List<(int, String, int?)> cues(NarratedText text, List<BlockTiming> times) =>
      [
        for (final (:start, :sentence) in text.cuesOf(times))
          (start.inSeconds, sentence.text, sentence.flow),
      ];

  test('follows the sentences of a paragraph', () {
    final block = _copy(0, 'One two three. Four five. Six.');
    final text = match('<p>One <b>two</b> three. Four five. Six.</p>', [block]);
    expect(cues(text, [_timing(0, block)]), [
      (0, 'One two three.', 0),
      (3, 'Four five.', 0),
      (5, 'Six.', 0),
    ]);
  });

  test('finds its way past a formula put into words', () {
    const block = NarratedBlock(
      documentIndex: 0,
      speech: 'Say x squared is big. Then stop.',
      spans: [
        (speechStart: 0, speechEnd: 4, sourceStart: 0, isAtomic: false),
        (speechStart: 4, speechEnd: 13, sourceStart: 4, isAtomic: true),
        (speechStart: 13, speechEnd: 32, sourceStart: 9, isAtomic: false),
      ],
    );
    final text = match(
      '<p>Say <mjx-container aria-label="x^2"></mjx-container> is big. '
      'Then stop.</p>',
      [block],
    );
    expect(cues(text, [_timing(0, block)]), [
      (0, 'Say x squared is big.', 0),
      (4, 'Then stop.', 0),
    ]);
  });

  test('reads a footnote where it belongs without losing its place', () {
    final blocks = [
      const NarratedBlock(speech: 'A title. By somebody.'),
      _copy(0, 'The first paragraph is right here.'),
      const NarratedBlock(documentIndex: 2, speech: 'Footnote 1: An aside.'),
      _copy(1, 'The second paragraph is right here.'),
    ];
    final text = match(
      '<p>The first paragraph is right here.</p>'
      '<p>The second paragraph is right here.</p>',
      blocks,
    );
    expect(
      cues(text, [
        const BlockTiming(block: 0, start: 0, end: 4000),
        _timing(1, blocks[1], from: 4),
        const BlockTiming(block: 2, start: 10000, end: 12000),
        _timing(3, blocks[3], from: 12),
      ]),
      [
        (0, 'A title.', null),
        (1, 'By somebody.', null),
        (4, 'The first paragraph is right here.', 0),
        (10, 'Footnote 1: An aside.', null),
        (12, 'The second paragraph is right here.', 1),
      ],
    );
  });

  test('survives an edit made since', () {
    final blocks = [
      _copy(0, 'This has some old words in it that were changed later.'),
      _copy(1, 'This paragraph was taken out of the post altogether.'),
      _copy(2, 'And this last one was left as it had been before.'),
    ];
    final text = match(
      '<p>This has some entirely new words in it that were changed later.</p>'
      '<p>Here is something that the narration knows nothing about.</p>'
      '<p>And this last one was left as it had been before.</p>',
      blocks,
    );
    expect(cues(text, [_timing(0, blocks[0])]).single.$3, 0);
    expect(cues(text, [_timing(1, blocks[1])]).single.$3, isNull);
    expect(cues(text, [_timing(2, blocks[2])]).single.$3, 2);
  });

  test('a word that turns up everywhere is not matched far away', () {
    final blocks = [_copy(0, 'Yes.'), _copy(1, 'A paragraph of its own here.')];
    final filler = 'word ' * 60;
    final text = match(
      '<p>$filler</p><p>Yes.</p><p>A paragraph of its own here.</p>',
      blocks,
    );
    expect(cues(text, [_timing(0, blocks[0])]).single.$3, isNull);
    expect(cues(text, [_timing(1, blocks[1])]).single.$3, 2);
  });

  group('starting at a place in the post', () {
    final blocks = [
      _copy(0, 'One two. Three four.'),
      _copy(1, 'Five six. Seven eight.'),
    ];
    final text = match(
      '<p>One two. Three four.</p><pre>code</pre>'
      '<p>Five six. Seven eight.</p>',
      blocks,
    );
    final timings = [_timing(0, blocks[0]), _timing(1, blocks[1])];

    test('begins with the sentence there', () {
      final place = text.find((block: 2, flow: 1, offset: 16))!;
      expect(place.part, 1);
      expect(NarratedText.timeOf(place, timings), const Duration(seconds: 2));
    });

    test('goes to what comes next where nothing is read', () {
      final place = text.find((block: 1, flow: null, offset: 0))!;
      expect(place.part, 1);
      expect(NarratedText.timeOf(place, timings), Duration.zero);
      expect(text.find((block: 9, flow: null, offset: 0)), isNull);
    });
  });
}
