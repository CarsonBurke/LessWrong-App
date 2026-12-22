import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';

/// A voice the site reads posts in.
class NarrationVoice extends Equatable {
  const NarrationVoice({
    required this.id,
    required this.name,
    this.description = '',
  });

  factory NarrationVoice.fromJson(Json json) => NarrationVoice(
    id: json.string('voiceId'),
    name: json.string('name'),
    description: json.string('description'),
  );

  /// Stands for whichever voice the author of a post was given.
  static const authorId = 'author';

  static const fields = 'voiceId name description';

  final String id;
  final String name;
  final String description;

  @override
  List<Object?> get props => [id, name, description];
}

/// What the site's narration of a post says, block by block, and the parts it
/// is recorded in.
class NarrationScript {
  const NarrationScript({
    required this.id,
    required this.blocks,
    required this.parts,
  });

  final String id;

  /// In the order they are read. A footnote comes right after the paragraph
  /// that refers to it.
  final List<NarratedBlock> blocks;
  final List<NarrationPart> parts;
}

/// A piece of [NarratedBlock.speech] and the piece of the post it was made
/// from. Both are the same, letter by letter, unless it is atomic.
typedef NarratedSpan = ({
  int speechStart,
  int speechEnd,
  int sourceStart,
  bool isAtomic,
});

class NarratedBlock {
  const NarratedBlock({
    required this.speech,
    this.documentIndex,
    this.spans = const [],
  });

  factory NarratedBlock.fromJson(Json json) => NarratedBlock(
    speech: json.string('speech'),
    documentIndex: json.integerOrNull('documentIndex'),
    spans: [
      for (final span in json.objects('spans'))
        (
          speechStart: span.integer('speechStart'),
          speechEnd: span.integer('speechEnd'),
          sourceStart: span.integer('sourceStart'),
          isAtomic: span.boolean('atomic'),
        ),
    ],
  );

  final String speech;

  /// Its place among the blocks of the post, or `null` for what was added,
  /// such as the title.
  final int? documentIndex;
  final List<NarratedSpan> spans;
}

/// A minute or two of a narration, made only once somebody listens to it.
class NarrationPart {
  const NarrationPart({
    required this.id,
    required this.startBlock,
    required this.endBlock,
    required this.characters,
  });

  factory NarrationPart.fromJson(Json json) => NarrationPart(
    id: json.string('_id'),
    startBlock: json.integer('startBlockIndex'),
    endBlock: json.integer('endBlockIndex'),
    characters: json.integer('characterCount'),
  );

  static const fields = '_id startBlockIndex endBlockIndex characterCount';

  final String id;

  /// Into [NarrationScript.blocks]. The end is not included.
  final int startBlock;
  final int endBlock;
  final int characters;

  /// How long it probably takes to read.
  Duration get estimate => Duration(milliseconds: characters * 68);
}

/// The sound of a [NarrationPart] in one voice.
class NarrationAudio {
  const NarrationAudio({
    required this.partId,
    required this.audioUrl,
    required this.timingsUrl,
    required this.duration,
  });

  factory NarrationAudio.fromJson(Json json) => NarrationAudio(
    partId: json.string('narrationSegmentId'),
    audioUrl: json.string('audioUrl'),
    timingsUrl: json.string('timingsUrl'),
    duration: Duration(milliseconds: json.integer('durationMs')),
  );

  static const fields = 'narrationSegmentId audioUrl timingsUrl durationMs';

  final String partId;
  final String audioUrl;
  final String timingsUrl;
  final Duration duration;
}

/// When a block is read, in milliseconds into the part it belongs to, and
/// when each word of it that is also in the post.
class BlockTiming {
  const BlockTiming({
    required this.block,
    required this.start,
    required this.end,
    this.words = const [],
  });

  factory BlockTiming.fromJson(Json json) => BlockTiming(
    block: json.integer('blockIndex'),
    start: json.integer('startMs'),
    end: json.integer('endMs'),
    words: [
      if (json['words'] case final List<Object?> words)
        for (final word in words)
          if (word case [final num start, _, final num source, ...])
            (start: start.toInt(), source: source.toInt()),
    ],
  );

  final int block;
  final int start;
  final int end;
  final List<({int start, int source})> words;
}
