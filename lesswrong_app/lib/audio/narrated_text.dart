import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:lesswrong_app/audio/speech_script.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/models/models.dart';

/// What is being said from `start` on.
typedef Cue = ({Duration start, SpokenSentence sentence});

/// A word of the post: where it is on the page, and where in the narration.
typedef _Anchor = ({int source, int flow, int offset});

typedef _Word = ({String text, int at});

/// Where the words of a narration stand in the post.
///
/// The two are matched word by word, since neither is a copy of the other: the
/// narration puts formulas, pictures and tables into words, reads footnotes
/// where they are referred to, and may have been made before the post was last
/// edited. What has no counterpart is still heard, only not highlighted.
class NarratedText {
  NarratedText(this._script, this._document) {
    _match();
  }

  final NarrationScript _script;
  final ContentDocument _document;

  /// For every block of the script, its words that are also on the page.
  late final List<List<_Anchor>> _anchors = List.generate(
    _script.blocks.length,
    (_) => [],
  );

  final Map<int, List<SpokenSentence>> _sentences = {};

  static final RegExp _word = RegExp(r'[\p{L}\p{N}]+', unicode: true);

  static Iterable<_Word> _wordsIn(String text, [int from = 0]) => _word
      .allMatches(text)
      .map((match) => (text: match[0]!, at: from + match.start));

  List<SpokenSentence> _sentencesOf(int flow) => _sentences[flow] ??= () {
    final (flow: text, :block) = _document.flows[flow];
    return SpeechScript.sentencesOf(text, block).toList();
  }();

  void _match() {
    final page = [
      for (final (:flow, block: _) in _document.flows)
        for (final (:text, :at) in _wordsIn(flow.plainText))
          (text: text, flow: flow.index, offset: at),
    ];
    // Footnotes are read out of order, but numbered in the order of the page.
    final inOrder = _script.blocks.indexed
        .where((entry) => entry.$2.documentIndex != null)
        .sortedBy<num>((entry) => entry.$2.documentIndex!);
    var cursor = 0;
    for (final (index, block) in inOrder) {
      final words = [
        for (final span in block.spans)
          if (!span.isAtomic && span.speechEnd <= block.speech.length)
            ..._wordsIn(
              block.speech.substring(span.speechStart, span.speechEnd),
              span.sourceStart,
            ),
      ];
      final start = _find(page, words, from: cursor);
      if (start == null) continue;
      var (at, word) = start;
      while (at < page.length && word < words.length) {
        if (page[at].text == words[word].text) {
          _anchors[index].add((
            source: words[word].at,
            flow: page[at].flow,
            offset: page[at].offset,
          ));
          at++;
          word++;
          cursor = at;
          continue;
        }
        final step = _resume(page, words, at, word);
        if (step == null) break;
        at += step.$1;
        word += step.$2;
      }
    }
  }

  /// How many words in a row leave no doubt.
  static const _certain = 5;

  static bool _agree(
    List<({String text, int flow, int offset})> page,
    List<_Word> words,
    int at,
    int word,
    int length,
  ) {
    if (at + length > page.length || word + length > words.length) return false;
    for (var index = 0; index < length; index++) {
      if (page[at + index].text != words[word + index].text) return false;
    }
    return true;
  }

  /// Where on the page a block begins: usually where the last one ended, or a
  /// little further on, past what is not read out.
  static (int, int)? _find(
    List<({String text, int flow, int offset})> page,
    List<_Word> words, {
    required int from,
  }) {
    if (words.isEmpty) return null;
    final length = math.min(_certain, words.length);
    // A word or two could turn up anywhere.
    final near = math.min(page.length, from + (length < _certain ? 40 : 300));
    for (var word = 0; word <= math.min(6, words.length - length); word++) {
      for (var at = from; at < near; at++) {
        if (_agree(page, words, at, word, length)) return (at, word);
      }
    }
    if (length < _certain) return null;
    for (var at = near; at < page.length; at++) {
      if (_agree(page, words, at, 0, length)) return (at, 0);
    }
    return null;
  }

  /// The least to skip on either side for the two to agree again.
  static (int, int)? _resume(
    List<({String text, int flow, int offset})> page,
    List<_Word> words,
    int at,
    int word,
  ) {
    for (var skipped = 1; skipped <= 24; skipped++) {
      for (var onPage = 0; onPage <= skipped; onPage++) {
        final next = word + skipped - onPage;
        final length = math.min(2, words.length - next);
        if (length > 0 && _agree(page, words, at + onPage, next, length)) {
          return (onPage, skipped - onPage);
        }
      }
    }
    return null;
  }

  /// Where in the narration a place in the post is read, by the beginning of
  /// its sentence. `null` if nothing from there on is.
  ({int part, int block, int source})? find(SpokenPlace place) {
    final (:block, :flow, :offset) = place;
    final target = flow == null || flow >= _document.flows.length
        ? null
        : _sentencesOf(flow).firstWhereOrNull((it) => it.end > offset);
    final from = target?.start ?? offset;
    ({int part, int block, int source})? found;
    _Anchor? nearest;
    for (final (index, anchors) in _anchors.indexed) {
      for (final anchor in anchors) {
        final isAfter = flow == null
            ? _document.flows[anchor.flow].block >= block
            : anchor.flow > flow ||
                  (anchor.flow == flow && anchor.offset >= from);
        if (!isAfter) continue;
        final isNearer =
            nearest == null ||
            anchor.flow < nearest.flow ||
            (anchor.flow == nearest.flow && anchor.offset < nearest.offset);
        if (isNearer) {
          nearest = anchor;
          found = (
            part: _script.parts.indexWhere(
              (part) => part.startBlock <= index && index < part.endBlock,
            ),
            block: index,
            source: anchor.source,
          );
        }
        // Within a block, words follow each other.
        break;
      }
    }
    return found == null || found.part < 0 ? null : found;
  }

  /// When what [find] found is said, within its part.
  static Duration timeOf(
    ({int part, int block, int source}) place,
    List<BlockTiming> timings,
  ) {
    final timing = timings.firstWhereOrNull(
      (timing) => timing.block == place.block,
    );
    if (timing == null) return Duration.zero;
    final word = timing.words.lastWhereOrNull(
      (word) => word.source <= place.source,
    );
    return Duration(milliseconds: word?.start ?? timing.start);
  }

  /// What is said when, throughout a part.
  List<Cue> cuesOf(List<BlockTiming> timings) {
    final cues = <Cue>[];
    void add(int start, SpokenSentence sentence) {
      if (cues.lastOrNull?.sentence == sentence) return;
      cues.add((start: Duration(milliseconds: start), sentence: sentence));
    }

    for (final timing in timings) {
      if (timing.block >= _script.blocks.length) continue;
      final anchors = _anchors[timing.block];
      if (anchors.isEmpty || timing.words.isEmpty) {
        _addUnmatched(timing, add);
        continue;
      }
      var anchor = 0;
      for (final (index, word) in timing.words.indexed) {
        while (anchor + 1 < anchors.length &&
            anchors[anchor + 1].source <= word.source) {
          anchor++;
        }
        final (source: _, :flow, :offset) = anchors[anchor];
        final sentence = _sentencesOf(flow).firstWhereOrNull(
          (sentence) => sentence.end > offset,
        );
        if (sentence == null) continue;
        add(index == 0 ? timing.start : word.start, sentence);
      }
    }
    return cues;
  }

  /// Spreads the sentences of a block over the time it takes.
  void _addUnmatched(
    BlockTiming timing,
    void Function(int start, SpokenSentence sentence) add,
  ) {
    final speech = _script.blocks[timing.block].speech;
    final sentences = SpeechScript.split(speech);
    final length = sentences.fold(0, (sum, it) => sum + it.length);
    var said = 0;
    for (final sentence in sentences) {
      add(
        timing.start + (timing.end - timing.start) * said ~/ length,
        SpokenSentence(text: sentence, flow: null, block: 0, start: 0, end: 0),
      );
      said += sentence.length;
    }
  }
}
