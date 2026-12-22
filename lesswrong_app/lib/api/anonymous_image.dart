import 'dart:convert';
import 'dart:typed_data';

/// A picture without what cameras and editors note in it: where and when it
/// was taken, with what, and by whom.
///
/// The picture itself is left as it is, animations, colours and all.
extension type const AnonymousImage._(Uint8List bytes) {
  /// Cleans the picture in the file [bytes]. Throws a [FormatException] if it
  /// is of a kind whose notes could not be found, rather than let them through.
  factory AnonymousImage(Uint8List bytes) {
    final reader = _Reader(bytes);
    return AnonymousImage._(switch (bytes) {
      [0xFF, 0xD8, 0xFF, ...] => _jpeg(reader),
      [0x89, 0x50, 0x4E, 0x47, ...] => _png(reader),
      _ when reader.text(0, 4) == 'GIF8' => _gif(reader),
      _ when reader.text(0, 4) == 'RIFF' && reader.text(8, 4) == 'WEBP' =>
        _webp(reader),
      _ when reader.text(4, 4) == 'ftyp' => _heif(reader),
      _ => throw const FormatException('Not a known kind of picture'),
    });
  }

  static Uint8List _jpeg(_Reader file) {
    final clean = BytesBuilder(copy: false)..add(file.slice(0, 2));
    var at = 2;
    while (true) {
      if (file.byte(at) != 0xFF) throw const FormatException('Bad JPEG');
      final marker = file.byte(at + 1);
      // Padding.
      if (marker == 0xFF) {
        at++;
        continue;
      }
      // The end. Phones append videos and depth maps, with notes of their own.
      if (marker == 0xD9) {
        clean.add(file.slice(at, at + 2));
        return clean.takeBytes();
      }
      final start = at;
      at += 2 + file.uint16(at + 2);
      final length = at - start;
      final isKept = switch (marker) {
        0xE0 => file.text(start + 4, 4) == 'JFIF',
        // Colours come out wrong without these two.
        0xE2 => length > 15 && file.text(start + 4, 11) == 'ICC_PROFILE',
        0xEE => length > 9 && file.text(start + 4, 5) == 'Adobe',
        // Notes of all kinds.
        >= 0xE0 && <= 0xEF || 0xFE => false,
        _ => true,
      };
      if (isKept) {
        clean.add(file.slice(start, at));
      } else if (marker == 0xE1 &&
          length > 10 &&
          file.text(start + 4, 4) == 'Exif') {
        // Which way is up is the one note that shows.
        if (_orientation(file.part(start + 10, at)) case final orientation?) {
          clean.add(_orientationOnly(orientation));
        }
      }
      if (marker != 0xDA) continue;
      // The picture itself follows, up to the next marker that is not part of
      // it.
      final scan = at;
      while (file.byte(at) != 0xFF ||
          file.byte(at + 1) == 0 ||
          (file.byte(at + 1) >= 0xD0 && file.byte(at + 1) <= 0xD7)) {
        at++;
      }
      clean.add(file.slice(scan, at));
    }
  }

  /// Which of the eight ways to turn it a picture's Exif notes ask for, or
  /// `null` if it is upright already.
  static int? _orientation(_Reader exif) {
    try {
      final endian = switch (exif.text(0, 2)) {
        'II' => Endian.little,
        'MM' => Endian.big,
        _ => null,
      };
      if (endian == null) return null;
      final directory = exif.uint32(4, endian);
      final count = exif.uint16(directory, endian);
      for (var index = 0; index < count; index++) {
        final entry = directory + 2 + index * 12;
        if (exif.uint16(entry, endian) != 0x0112) continue;
        final orientation = exif.uint16(entry + 8, endian);
        return orientation > 1 && orientation <= 8 ? orientation : null;
      }
    } on FormatException {
      // Of no use to anyone else either.
    }
    return null;
  }

  static Uint8List _orientationOnly(int orientation) => Uint8List.fromList([
    ...[0xFF, 0xE1, 0, 34],
    ...ascii.encode('Exif\x00\x00'),
    // A big-endian header, and a directory with a single entry.
    ...ascii.encode('MM\x00*'),
    ...[0, 0, 0, 8, 0, 1],
    ...[0x01, 0x12, 0, 3, 0, 0, 0, 1, 0, orientation, 0, 0],
    ...[0, 0, 0, 0],
  ]);

  static Uint8List _png(_Reader file) {
    final clean = BytesBuilder(copy: false)..add(file.slice(0, 8));
    for (var at = 8; ;) {
      final type = file.text(at + 4, 4);
      final end = at + 12 + file.uint32(at);
      if (!const {
        'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME', 'caBX', //
      }.contains(type)) {
        clean.add(file.slice(at, end));
      }
      if (type == 'IEND') return clean.takeBytes();
      at = end;
    }
  }

  static Uint8List _gif(_Reader file) {
    /// After a colour table, if the flags at [flags] announce one.
    int afterColours(int at, int flags) => file.byte(flags) & 0x80 == 0
        ? at
        : at + 3 * (2 << (file.byte(flags) & 7));
    int afterBlocks(int at) {
      var end = at;
      while (file.byte(end) != 0) {
        end += 1 + file.byte(end);
      }
      return end + 1;
    }

    var at = afterColours(13, 10);
    final clean = BytesBuilder(copy: false)..add(file.slice(0, at));
    while (true) {
      final start = at;
      switch (file.byte(at)) {
        case 0x3B:
          clean.addByte(0x3B);
          return clean.takeBytes();
        case 0x2C:
          at = afterBlocks(afterColours(at + 10, at + 9) + 1);
          clean.add(file.slice(start, at));
        case 0x21:
          at = afterBlocks(at + 2);
          final isKept = switch (file.byte(start + 1)) {
            // How long to show each image, and how often to repeat them.
            0xF9 => true,
            0xFF => const {
              'NETSCAPE2.0',
              'ANIMEXTS1.0',
            }.contains(file.text(start + 3, 11)),
            _ => false,
          };
          if (isKept) clean.add(file.slice(start, at));
        default:
          throw const FormatException('Bad GIF');
      }
    }
  }

  static Uint8List _webp(_Reader file) {
    final clean = BytesBuilder(copy: false);
    final end = 8 + file.uint32(4, Endian.little);
    for (var at = 12; at < end;) {
      final type = file.text(at, 4);
      final length = file.uint32(at + 4, Endian.little);
      // Chunks are padded to an even length.
      final next = at + 8 + length + length % 2;
      if (type == 'VP8X') {
        // Says which other chunks there are.
        final header = Uint8List.fromList(file.slice(at, next));
        header[8] &= ~0x0C;
        clean.add(header);
      } else if (const {
        'VP8 ', 'VP8L', 'ALPH', 'ANIM', 'ANMF', 'ICCP', //
      }.contains(type)) {
        clean.add(file.slice(at, next));
      }
      at = next;
    }
    final length = ByteData(4)..setUint32(0, clean.length + 4, Endian.little);
    return (BytesBuilder(copy: false)
          ..add(ascii.encode('RIFF'))
          ..add(length.buffer.asUint8List())
          ..add(ascii.encode('WEBP'))
          ..add(clean.takeBytes()))
        .takeBytes();
  }

  /// HEIC and AVIF. These refer to their parts by where in the file they are,
  /// so notes are blanked instead of removed. Which way is up is not among
  /// them.
  static Uint8List _heif(_Reader file) {
    final clean = Uint8List.fromList(file.bytes);
    for (final box in file.boxes(0, file.length)) {
      switch (box.type) {
        case 'ftyp' || 'mdat' || 'moov' || 'free':
          break;
        case 'meta':
          for (final (start, end) in _heifNotes(file, box)) {
            clean.fillRange(start, end, 0);
          }
        default:
          // A video that goes with the picture, for one.
          clean
            ..setAll(box.start + 4, ascii.encode('free'))
            ..fillRange(box.content, box.end, 0);
      }
    }
    return clean;
  }

  /// Where the notes are that [meta] lists.
  static Iterable<(int, int)> _heifNotes(_Reader file, _Box meta) sync* {
    final boxes = {
      for (final box in file.boxes(meta.content + 4, meta.end)) box.type: box,
    };
    final (information, locations) = (boxes['iinf'], boxes['iloc']);
    if (information == null || locations == null) {
      throw const FormatException('Bad HEIF');
    }

    final notes = <int>{};
    final hasLongCount = file.byte(information.content) > 0;
    for (final box in file.boxes(
      information.content + (hasLongCount ? 8 : 6),
      information.end,
    )) {
      final version = file.byte(box.content);
      if (box.type != 'infe' || version < 2) {
        throw const FormatException('Bad HEIF');
      }
      final id = box.content + 4;
      final hasLongId = version > 2;
      if (const {
        'Exif', 'mime', 'uri ', //
      }.contains(file.text(id + (hasLongId ? 6 : 4), 4))) {
        notes.add(hasLongId ? file.uint32(id) : file.uint16(id));
      }
    }
    if (notes.isEmpty) return;

    var at = locations.content;
    final version = file.byte(at);
    final (offsetSize, lengthSize) = (
      file.byte(at + 4) >> 4,
      file.byte(at + 4) & 15,
    );
    final (baseSize, indexSize) = (
      file.byte(at + 5) >> 4,
      version == 0 ? 0 : file.byte(at + 5) & 15,
    );
    at += 6;
    int next(int size) {
      final value = switch (size) {
        0 => 0,
        2 => file.uint16(at),
        4 => file.uint32(at),
        8 => file.uint32(at) << 32 | file.uint32(at + 4),
        _ => throw const FormatException('Bad HEIF'),
      };
      at += size;
      return value;
    }

    final idSize = version < 2 ? 2 : 4;
    final count = next(idSize);
    for (var item = 0; item < count; item++) {
      final isNote = notes.contains(next(idSize));
      final method = version == 0 ? 0 : next(2) & 15;
      // Which file it is in. This one, always.
      at += 2;
      final base = next(baseSize);
      final extents = next(2);
      for (var extent = 0; extent < extents; extent++) {
        at += indexSize;
        final offset = base + next(offsetSize);
        final length = next(lengthSize);
        if (!isNote) continue;
        final origin = switch (method) {
          0 => 0,
          1 => boxes['idat']?.content,
          _ => null,
        };
        if (origin == null) throw const FormatException('Bad HEIF');
        // All of the file, picture included.
        if (length == 0) throw const FormatException('Bad HEIF');
        final start = file._checked(origin + offset, origin + offset + length);
        yield (start, start + length);
      }
    }
  }
}

/// A part of a HEIF file.
typedef _Box = ({String type, int start, int content, int end});

/// Reads numbers and names from a file. Throws a [FormatException] past its
/// end.
class _Reader {
  _Reader(this.bytes) : _data = ByteData.sublistView(bytes);

  final Uint8List bytes;
  final ByteData _data;

  int get length => bytes.length;

  int byte(int at) => _data.getUint8(_checked(at, at + 1));
  int uint16(int at, [Endian endian = Endian.big]) =>
      _data.getUint16(_checked(at, at + 2), endian);
  int uint32(int at, [Endian endian = Endian.big]) =>
      _data.getUint32(_checked(at, at + 4), endian);
  String text(int at, int length) =>
      latin1.decode(slice(at, at + length), allowInvalid: true);

  Uint8List slice(int start, int end) =>
      Uint8List.sublistView(bytes, _checked(start, end), end);

  int _checked(int start, int end) {
    if (start < 0 || end < start || end > length) {
      throw const FormatException('The picture is damaged');
    }
    return start;
  }

  _Reader part(int start, int end) => _Reader(slice(start, end));

  Iterable<_Box> boxes(int start, int end) sync* {
    for (var at = start; at < end;) {
      final size = uint32(at);
      final boxEnd = switch (size) {
        0 => end,
        1 => at + (uint32(at + 8) << 32 | uint32(at + 12)),
        _ => at + size,
      };
      final content = at + (size == 1 ? 16 : 8);
      if (boxEnd < content || boxEnd > end) {
        throw const FormatException('Bad HEIF');
      }
      yield (
        type: text(at + 4, 4),
        start: at,
        content: content,
        end: boxEnd,
      );
      at = boxEnd;
    }
  }
}
