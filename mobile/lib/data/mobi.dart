import 'dart:convert';
import 'dart:typed_data';

/// Bounded, offline reader for the legacy MOBI rendition (including dual books).
/// KF8 needs a separate skeleton/fragment reconstruction and is rejected here.
class MobiBook {
  final String? title;
  final String markup;
  const MobiBook(this.title, this.markup);

  static const textLimit = 2 * 1024 * 1024;
  static Never invalid() => throw const FormatException('Invalid MOBI file.');

  static MobiBook read(Uint8List bytes) {
    if (bytes.length < 78 ||
        ascii.decode(bytes.sublist(60, 68), allowInvalid: true) != 'BOOKMOBI') {
      invalid();
    }
    final data = ByteData.sublistView(bytes);
    final count = data.getUint16(76);
    final tableEnd = 78 + count * 8;
    if (count < 2 || count > 10000 || tableEnd > bytes.length) invalid();
    final offsets = <int>[];
    for (var i = 0; i < count; i++) {
      final offset = data.getUint32(78 + i * 8);
      if (offset < tableEnd ||
          offset >= bytes.length ||
          (offsets.isNotEmpty && offset <= offsets.last)) {
        invalid();
      }
      offsets.add(offset);
    }
    offsets.add(bytes.length);
    Uint8List record(int index) =>
        Uint8List.sublistView(bytes, offsets[index], offsets[index + 1]);
    final header = record(0);
    if (header.length < 0x78 ||
        ascii.decode(header.sublist(16, 20), allowInvalid: true) != 'MOBI') {
      invalid();
    }
    final h = ByteData.sublistView(header);
    final headerLength = h.getUint32(20);
    if (headerLength < 0x68 || 16 + headerLength > header.length) invalid();
    final compression = h.getUint16(0);
    final textLength = h.getUint32(4);
    final textRecords = h.getUint16(8);
    if (h.getUint16(12) != 0 ||
        (headerLength >= 0xa4 && h.getUint32(0xac) != 0)) {
      throw const FormatException(
        'DRM-protected MOBI books are not supported.',
      );
    }
    if (h.getUint32(36) >= 8) {
      throw const FormatException(
        'KF8-only MOBI books are not supported. Use EPUB.',
      );
    }
    if (compression != 1 && compression != 2) {
      throw const FormatException('Unsupported MOBI compression. Use EPUB.');
    }
    final encoding = h.getUint32(28);
    if (encoding != 65001 && encoding != 1252) {
      throw const FormatException('Unsupported MOBI text encoding.');
    }
    if (textLength > textLimit) {
      throw const FormatException(
        'MOBI text exceeds the 2 MiB processing limit.',
      );
    }
    if (textRecords == 0 || textRecords >= count || textLength == 0) invalid();
    final titleOffset = h.getUint32(84), titleLength = h.getUint32(88);
    if (titleOffset + titleLength > header.length) invalid();
    final title = decode(
      header.sublist(titleOffset, titleOffset + titleLength),
      encoding,
    ).trim();
    final flags = headerLength >= 0xe4 && h.getUint32(0x68) >= 5
        ? h.getUint16(0xf2)
        : 0;
    final text = BytesBuilder(copy: false);
    for (var i = 1; i <= textRecords; i++) {
      final packed = trimRecord(record(i), flags);
      final unpacked = compression == 1 ? packed : palmDoc(packed);
      if (unpacked.length > 65536 ||
          text.length + unpacked.length > textLimit) {
        throw const FormatException('MOBI text exceeds processing limits.');
      }
      text.add(unpacked);
    }
    final raw = text.takeBytes();
    if (raw.length < textLength) invalid();
    return MobiBook(
      title.isEmpty ? null : title,
      decode(raw.sublist(0, textLength), encoding),
    );
  }

  static Uint8List trimRecord(Uint8List bytes, int flags) {
    var end = bytes.length;
    for (var bits = flags >> 1; bits != 0; bits >>= 1) {
      if (bits & 1 == 0) continue;
      var size = 0, shift = 0;
      var cursor = end;
      while (true) {
        if (cursor == 0 || shift == 28) invalid();
        final byte = bytes[--cursor];
        size |= (byte & 0x7f) << shift;
        if (byte & 0x80 != 0) break;
        shift += 7;
      }
      if (size < end - cursor || size > end) invalid();
      end -= size;
    }
    if (flags & 1 != 0) {
      if (end == 0) invalid();
      end -= (bytes[end - 1] & 3) + 1;
      if (end < 0) invalid();
    }
    return Uint8List.sublistView(bytes, 0, end);
  }

  static Uint8List palmDoc(Uint8List input) {
    final output = <int>[];
    var cursor = 0;
    while (cursor < input.length) {
      final byte = input[cursor++];
      if (byte >= 1 && byte <= 8) {
        if (cursor + byte > input.length) invalid();
        output.addAll(input.sublist(cursor, cursor + byte));
        cursor += byte;
      } else if (byte < 128) {
        output.add(byte);
      } else if (byte >= 192) {
        output.addAll([32, byte ^ 128]);
      } else {
        if (cursor == input.length) invalid();
        final pair = (byte << 8) | input[cursor++];
        final distance = (pair >> 3) & 0x7ff;
        if (distance == 0 || distance > output.length) invalid();
        for (var n = (pair & 7) + 3; n > 0; n--) {
          output.add(output[output.length - distance]);
        }
      }
      if (output.length > 65536) {
        throw const FormatException('MOBI text exceeds processing limits.');
      }
    }
    return Uint8List.fromList(output);
  }

  static String decode(List<int> bytes, int encoding) {
    if (encoding == 65001) return utf8.decode(bytes);
    const high = [
      0x20ac,
      0x81,
      0x201a,
      0x192,
      0x201e,
      0x2026,
      0x2020,
      0x2021,
      0x2c6,
      0x2030,
      0x160,
      0x2039,
      0x152,
      0x8d,
      0x17d,
      0x8f,
      0x90,
      0x2018,
      0x2019,
      0x201c,
      0x201d,
      0x2022,
      0x2013,
      0x2014,
      0x2dc,
      0x2122,
      0x161,
      0x203a,
      0x153,
      0x9d,
      0x17e,
      0x178,
    ];
    return String.fromCharCodes(
      bytes.map((b) => b >= 128 && b < 160 ? high[b - 128] : b),
    );
  }
}
