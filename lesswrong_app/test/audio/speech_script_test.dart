import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/content/content_parser.dart';

void main() {
  SpeechScript script(String html, {String title = ''}) =>
      SpeechScript.of(ContentParser.parse(html), title: title);
  List<String> spoken(String html) => [
    for (final sentence in script(html).sentences) sentence.text,
  ];

  test('goes sentence by sentence, after the title', () {
    final sentences = script(
      '<p>One thing. “Another!” Third?</p><p>Fourth</p>',
      title: 'Title. Author',
    ).sentences;
    expect(sentences.map((sentence) => sentence.text), [
      'Title. Author',
      'One thing.',
      '“Another!”',
      'Third?',
      'Fourth',
    ]);
    expect(sentences.map((sentence) => sentence.flow), [null, 0, 0, 0, 1]);
  });

  test('does not stop at abbreviations, initials and decimals', () {
    expect(spoken('<p>See e.g. Dr. Smith or J. Doe on 3.5 vs. The rest.</p>'), [
      'See e.g. Dr. Smith or J. Doe on 3.5 vs. The rest.',
    ]);
  });

  test('points back to the text on screen', () {
    const html = '<p>First.  <b>Second</b> one.</p>';
    final flow = ContentParser.parse(html).flows.single.flow;
    final second = script(html).sentences[1];
    expect(
      flow.plainText.substring(second.start, second.end),
      'Second one.',
    );
  });

  test('reads what can be read of formulas and links', () {
    expect(
      spoken(r'<p>If <span class="math-tex">\(x = y^2\)</span> then.</p>'),
      ['If x equals y squared then.'],
    );
    expect(
      spoken(r'<p>So <span class="math-tex">\(\sum_i^n x_i\)</span>.</p>'),
      ['So formula .'],
    );
    expect(
      spoken('<p>At https://www.example.com/a/b?c=d now</p>'),
      ['At example.com now'],
    );
  });

  test('leaves out code, tables and lines without words', () {
    expect(
      spoken(
        '<p>a</p><pre>code</pre><table><tr><td>cell</td></tr></table>'
        '<p>* * *</p><p>b</p>',
      ),
      ['a', 'b'],
    );
  });

  group('time', () {
    final long = script('<p>${'A sentence. One with more words. ' * 30}</p>');

    test('goes both ways', () {
      for (var index = 0; index < long.sentences.length; index++) {
        expect(long.indexAt(long.startOf(index)), index);
      }
      expect(long.indexAt(long.duration * 2), long.sentences.length - 1);
      expect(long.indexAt(Duration.zero), 0);
    });

    test('is about what it takes to say', () {
      // 240 words, at some 190 a minute.
      expect(long.duration.inSeconds, closeTo(76, 8));
    });
  });

  test(
    'starts at a place in the post, or after it if nothing is said there',
    () {
      final read = script(
        '<p>One. Two.</p><pre>code</pre><p>Three.</p>',
        title: 'Title',
      );
      expect(
        read.sentences[read.indexFrom((block: 0, flow: null, offset: 0))].text,
        'One.',
      );
      expect(
        read.sentences[read.indexFrom((block: 1, flow: null, offset: 0))].text,
        'Three.',
      );
      expect(
        read.sentences[read.indexFrom((block: 0, flow: 0, offset: 6))].text,
        'Two.',
      );
      expect(read.indexFrom((block: 9, flow: null, offset: 0)), 0);
    },
  );

  test('a passage is the rest of the paragraph', () {
    final read = script('<p>One. Two. Three.</p><p>Four.</p>');
    expect(read.endOfPassage(1), 3);
    expect(read.endOfPassage(3), 4);
  });

  test('guesses about how long it takes without working it all out', () {
    final document = ContentParser.parse(
      '<p>${'One of many sentences here. ' * 80}</p>'
      '<table><tr><td>${'Not read. ' * 200}</td></tr></table>',
    );
    final guess = SpeechScript.estimate(document).inSeconds;
    expect(guess, closeTo(SpeechScript.of(document).duration.inSeconds, 25));
    expect(guess, greaterThan(100));
  });
}
