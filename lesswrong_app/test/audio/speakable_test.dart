import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/audio/speakable.dart';

void main() {
  final cases = {
    // Engines name a quotation mark, or leave a gap where it was.
    'She said “no,” and "why?"': 'She said no, and why?',
    'It’s the authors’ ‘best’ guess': "It's the authors best guess",
    "'Tis a rock 'n' roll": 'Tis a rock n roll',
    'One thing — or two – or three - matters':
        'One thing, or two, or three, matters',
    'pages 10–12, 5-10% of 2026-09-28':
        'pages 10 to 12, 5 to 10 percent of '
        '2026-09-28',
    'a well-known off-by-one': 'a well-known off-by-one',
    'from -5 to −3': 'from minus 5 to minus 3',
    r'$1.5 million, $20k and €5':
        '1.5 million dollars, 20 thousand dollars '
        'and 5 euros',
    r'$100+ a month': '100 plus dollars a month',
    'It is (as they say) fine (really).': 'It is, as they say, fine, really.',
    '(Not quite.)': 'Not quite.',
    '[1]': '1',
    'e.g. this, i.e. that': 'for example, this, that is, that',
    'AI & ML, and/or R&D': 'AI and ML, and or R and D',
    'x = 3, p < 0.05, n ≥ 10': 'x equals 3, p less than 0.05, n at least 10',
    '~50 people': 'about 50 people',
    'C++ and 100+': 'C plus plus and 100 plus',
    'Well... maybe…': 'Well, maybe.',
    '#1 → #2': 'number 1 to number 2',
    '• *Very* `good` 🎉': 'Very good',
    'Really?!': 'Really?!',
    '3.14 and 1,000': '3.14 and 1,000',
    'Ωmega naïve 中文': 'Ωmega naïve 中文',
  };
  for (final MapEntry(key: written, value: spoken) in cases.entries) {
    test(written, () => expect(speakable(written), spoken));
  }

  test('leaves nothing that an engine would spell out', () {
    final marks = String.fromCharCodes([
      for (var code = 33; code < 0x2C00; code++) code,
    ]).replaceAll(RegExp(r'[\p{L}\p{M}\p{N}]', unicode: true), '');
    for (final mark in marks.split('')) {
      expect(
        speakable('one $mark two${mark}three $mark'),
        isNot(
          contains(RegExp(r"[^\p{L}\p{M}\p{N}\s.,;:!?'/-]", unicode: true)),
        ),
        reason: mark,
      );
    }
  });
}
