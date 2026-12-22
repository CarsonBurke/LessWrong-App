import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/content/model/content_document.dart';

/// A sentence to be read aloud, and where it stands in the post.
class SpokenSentence extends Equatable {
  const SpokenSentence({
    required this.text,
    required this.flow,
    required this.block,
    required this.start,
    required this.end,
  });

  /// As it is spoken, which can differ from what is written.
  final String text;

  /// [TextFlow.index], or `null` for words that are not in the post itself.
  final int? flow;

  /// The top-level block to have on screen.
  final int block;

  /// The range of characters within the flow.
  final int start;
  final int end;

  @override
  List<Object?> get props => [text, flow, block, start, end];
}

/// What a synthetic voice should say for a post.
///
/// Time is estimated from the number of characters, at normal speed, so that
/// it can be shown and moved through like a recording.
class SpeechScript {
  SpeechScript(this.sentences) {
    var characters = 0;
    for (final sentence in sentences) {
      _starts.add(characters);
      // The pause between sentences takes time too.
      characters += sentence.text.length + 4;
    }
    _length = characters;
  }

  /// Reads [document] from its first line, after an optional [title].
  ///
  /// Code, tables and set formulas are left out: spelled out loud, nobody can
  /// follow them.
  factory SpeechScript.of(ContentDocument document, {String title = ''}) {
    final sentences = [
      if (title.isNotEmpty)
        SpokenSentence(
          text: title,
          flow: null,
          block: 0,
          start: 0,
          end: 0,
        ),
    ];
    for (final (:flow, :block) in document.flows) {
      if (document.blocks[block] is TableBlock) continue;
      sentences.addAll(_sentencesOf(flow, block));
    }
    return SpeechScript(sentences);
  }

  /// How much English is read out in a second.
  static const _charactersPerSecond = 15;

  final List<SpokenSentence> sentences;
  final List<int> _starts = [];
  late final int _length;

  bool get isEmpty => sentences.isEmpty;

  Duration get duration => _time(_length);

  Duration startOf(int index) => _time(_starts[index]);

  /// The sentence being read at [position].
  int indexAt(Duration position) {
    final characters =
        position.inMilliseconds *
        _charactersPerSecond ~/
        Duration.millisecondsPerSecond;
    var low = 0;
    var high = sentences.length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (_starts[middle] <= characters) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low;
  }

  /// The first sentence at or after a place in the post.
  int indexFrom({required int block, int? flow, int offset = 0}) {
    final index = sentences.indexWhere(
      (sentence) => flow == null || sentence.flow == null
          ? sentence.flow != null && sentence.block >= block
          : sentence.flow! > flow ||
                (sentence.flow == flow && sentence.end > offset),
    );
    return index < 0 ? 0 : index;
  }

  /// Sentences from [index] that are spoken without a break: the rest of the
  /// paragraph, up to what an engine accepts at once.
  int endOfPassage(int index) {
    const limit = 2000;
    var length = 0;
    var end = index;
    while (end < sentences.length &&
        sentences[end].flow == sentences[index].flow &&
        (end == index || length + sentences[end].text.length < limit)) {
      length += sentences[end].text.length + 1;
      end++;
    }
    return end;
  }

  /// Rounded up, so that [indexAt] the start of a sentence is that sentence.
  static Duration _time(int characters) => Duration(
    milliseconds:
        (characters * Duration.millisecondsPerSecond / _charactersPerSecond)
            .ceil(),
  );

  /// A full stop, its closing quotes, and white space before what looks like
  /// the start of a sentence.
  static final RegExp _break = RegExp(
    r'''[.!?…]["'”’)\]]*[\s\uFFFC]+(?=["'“‘(\[]*[A-Z0-9])''',
  );
  static final RegExp _abbreviation = RegExp(
    r'(?:\b(?:e\.g|i\.e|cf|vs|etc|Dr|Mr|Mrs|Ms|Prof|St|No|Fig|Eq|al)'
    r'|\b[A-Z])\.$',
  );
  static final RegExp _url = RegExp(r'https?://(?:www\.)?([^/\s]+)\S*');
  static final RegExp _spaces = RegExp(r'\s+');
  static final RegExp _word = RegExp('[a-zA-Z0-9]');

  static Iterable<SpokenSentence> _sentencesOf(TextFlow flow, int block) sync* {
    final written = flow.plainText;
    final substitutes = <int, String>{};
    var offset = 0;
    for (final run in flow.runs) {
      switch (run) {
        case TextRun(isShifted: true, :final text):
          substitutes[offset] = ' $text ';
        case MathRun(:final tex):
          substitutes[offset] = ' ${_speakable(tex)} ';
        case TextRun() || FootnoteRun() || ImageRun():
          break;
      }
      offset += run.plainText.length;
    }

    SpokenSentence? sentence(int start, int stop) {
      var end = stop;
      while (end > start && written.substring(end - 1, end).trim().isEmpty) {
        end--;
      }
      final text = StringBuffer();
      for (var index = start; index < end; index++) {
        if (written.codeUnitAt(index) == 0xFFFC) {
          text.write(substitutes[index] ?? '');
        } else {
          text.writeCharCode(written.codeUnitAt(index));
        }
      }
      final spoken = text
          .toString()
          .replaceAllMapped(_url, (match) => match[1]!)
          .replaceAll(_spaces, ' ')
          .trim();
      if (!spoken.contains(_word)) return null;
      return SpokenSentence(
        text: spoken,
        flow: flow.index,
        block: block,
        start: start,
        end: end,
      );
    }

    var start = 0;
    for (final match in _break.allMatches(written)) {
      final stop = written.substring(start, match.start + 1);
      if (_abbreviation.hasMatch(stop)) continue;
      if (sentence(start, match.end) case final sentence?) yield sentence;
      start = match.end;
    }
    if (sentence(start, written.length) case final sentence?) yield sentence;
  }

  static final RegExp _simpleMath = RegExp(r'^[a-zA-Z0-9\s.,=+<>()%/^_{}-]+$');

  /// Names a short formula by its symbols, and any other only as a formula.
  static String _speakable(String tex) {
    if (tex.length > 24 || !_simpleMath.hasMatch(tex)) return 'formula';
    return tex
        .replaceAll('=', ' equals ')
        .replaceAll('<', ' is less than ')
        .replaceAll('>', ' is greater than ')
        .replaceAll('^2', ' squared')
        .replaceAll('^', ' to the ')
        .replaceAll(RegExp('[_{}]'), ' ');
  }
}
