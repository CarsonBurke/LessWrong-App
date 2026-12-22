import 'package:lesswrong_app/content/model/content_document.dart';

/// A place in the text of a post: a top-level block, and how far down it, from
/// 0 to 1.
typedef PlaceInText = ({int block, double within});

extension ReadingProgress on ContentDocument {
  /// What a block counts for besides its text, in characters. A picture takes
  /// a moment too.
  static const _perBlock = 80;

  /// How much was read with the text between [from] and [to] on the screen:
  /// 0 at its start, 1 with its end in view.
  ///
  /// Measured in text. The height of a page would not do, as that is a guess
  /// until all of it was on the screen, so that the same place would be a
  /// different part of the whole on each visit.
  double fractionRead({required PlaceInText from, required PlaceInText to}) {
    final sizes = List.filled(blocks.length, _perBlock);
    for (final (:flow, :block) in flows) {
      sizes[block] += flow.plainText.length;
    }
    var before = 0.0;
    var until = 0.0;
    var total = 0.0;
    for (final (block, size) in sizes.indexed) {
      before += size * _above(from, block);
      until += size * _above(to, block);
      total += size;
    }
    final unread = total - until;
    return unread <= 0 ? 1 : before / (before + unread);
  }

  /// How much of [block] lies above [place].
  static double _above(PlaceInText place, int block) =>
      block < place.block ? 1 : (block == place.block ? place.within : 0);
}
