import '../data/local_translation.dart';

typedef SourceTextRange = ({int start, int end});

/// A display-only view of a passage. Annotation ranges always address [source].
class ReaderText {
  final String source;
  final String text;
  final List<int> _starts;
  final List<int> _ends;

  ReaderText._(this.source, this.text, this._starts, this._ends);

  factory ReaderText.translated(String source, List<TranslatedRange> ranges) {
    final starts = <int>[], ends = <int>[];
    for (final range in ranges) {
      starts.addAll(List.filled(range.text.length, range.start));
      ends.addAll(List.filled(range.text.length, range.end));
    }
    return ReaderText._(source, ranges.map((r) => r.text).join(), starts, ends);
  }

  factory ReaderText(
    String source, {
    bool reflow = false,
    bool pdf = false,
    List<SourceTextRange> omitted = const [],
  }) {
    if (omitted.isNotEmpty) {
      final ranges =
          omitted
              .where(
                (r) =>
                    r.start >= 0 && r.end > r.start && r.end <= source.length,
              )
              .toList()
            ..sort((a, b) => a.start.compareTo(b.start));
      if (ranges.isEmpty) return ReaderText(source, reflow: reflow, pdf: pdf);
      final filtered = StringBuffer();
      final rawStarts = <int>[], rawEnds = <int>[];
      var utf16 = 0, point = 0, index = 0;
      for (final rune in source.runes) {
        while (index < ranges.length && ranges[index].end <= utf16) {
          index++;
        }
        if (index >= ranges.length || ranges[index].start > utf16) {
          filtered.writeCharCode(rune);
          rawStarts.add(point);
          rawEnds.add(point + 1);
        }
        utf16 += rune > 0xffff ? 2 : 1;
        point++;
      }
      final view = ReaderText(filtered.toString(), reflow: reflow, pdf: pdf);
      final left = reflow ? view.text.length - view.text.trimLeft().length : 0;
      final right = reflow ? view.text.trimRight().length : view.text.length;
      if (right <= left) return ReaderText._(source, '', [], []);
      return ReaderText._(
        source,
        view.text.substring(left, right),
        view._starts.sublist(left, right).map((i) => rawStarts[i]).toList(),
        view._ends.sublist(left, right).map((i) => rawEnds[i - 1]).toList(),
      );
    }
    // Map UTF-16 source boundaries to the API's Unicode code-point offsets.
    final rawOffsets = <int>[];
    var offset = 0;
    for (final rune in source.runes) {
      rawOffsets.add(offset);
      if (rune > 0xffff) rawOffsets.add(offset);
      offset++;
    }
    rawOffsets.add(offset);
    final output = StringBuffer();
    final starts = <int>[], ends = <int>[];
    void emit(String value, int start, int end) {
      output.write(value);
      for (var i = 0; i < value.length; i++) {
        starts.add(rawOffsets[start]);
        ends.add(rawOffsets[end]);
      }
    }

    void literal(int start, int end) {
      var cursor = start;
      for (final rune in source.substring(start, end).runes) {
        final value = String.fromCharCode(rune);
        emit(value, cursor, cursor + value.length);
        cursor += value.length;
      }
    }

    // Literal reading preserves every source character, including whitespace and
    // discretionary hyphens. Reflow is an explicit opt-in transformation only.
    if (!reflow) {
      var cursor = 0;
      if (pdf) {
        // PDFium's synthetic division marker is a control, not source spacing.
        // Hide it without joining lines or consuming any adjacent whitespace.
        for (final marker in RegExp(r'\u0002').allMatches(source)) {
          literal(cursor, marker.start);
          cursor = marker.end;
        }
      }
      literal(cursor, source.length);
      return ReaderText._(source, output.toString(), starts, ends);
    }

    // PDF text can encode the same printed division using several hyphen
    // characters, Unicode line separators and nonbreaking/zero-width spacing.
    const horizontal = r'[ \t\u00a0\u2000-\u200a\u202f\u205f\u3000\u200b]*';
    const physicalBreak = r'(?:\r\n|[\r\n\u0085\u2028])';
    // pdfrx's native PDFium adapter reads FPDFText_GetUnicode, which exposes
    // PDFium's synthetic line-division hyphen as U+0002, often without a newline.
    final pdfDivision = pdf
        ? r'(?<pdfdivision>(?<=[\p{L}\p{M}])\u0002'
              '$horizontal(?:$physicalBreak$horizontal)?'
              r'(?=\p{L}))|(?<pdfmarker>\u0002)|'
        : '';
    final pattern = reflow
        ? RegExp(
            '$pdfDivision'
            r'(?<division>(?<=[\p{L}\p{M}])[-\u2010\u2011\ufe63\uff0d\u00ad]'
            '$horizontal$physicalBreak$horizontal'
            r'(?=\p{L}))|(?<soft>\u00ad)|(?<break>'
            '$horizontal(?:$physicalBreak|\u2029)'
            '$horizontal(?:($physicalBreak|\u2029)$horizontal)*)',
            unicode: true,
          )
        : RegExp(r'\u00ad');
    var cursor = 0;
    for (final match in pattern.allMatches(source)) {
      literal(cursor, match.start);
      final value = match.group(0)!;
      if (reflow && match.namedGroup('break') != null) {
        final breaks = RegExp(r'\r\n|[\r\n\u0085\u2028\u2029]')
            .allMatches(value)
            .length;
        emit(
          breaks > 1 || value.contains('\u2029') ? '\n\n' : ' ',
          match.start,
          match.end,
        );
      }
      cursor = match.end;
    }
    literal(cursor, source.length);
    return ReaderText._(source, output.toString(), starts, ends);
  }

  /// Project original code-point bounds onto visible UTF-16 text. Hidden-only
  /// ranges have no projection; source data and persisted bounds stay untouched.
  SourceTextRange? displayRange(int start, int end) {
    if (start < 0 || end <= start || end > source.runes.length) return null;
    int lowerBound(List<int> values, bool Function(int) before) {
      var lo = 0, hi = values.length;
      while (lo < hi) {
        final mid = (lo + hi) ~/ 2;
        if (before(values[mid])) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      return lo;
    }

    final from = lowerBound(_ends, (v) => v <= start);
    final to = lowerBound(_starts, (v) => v < end);
    return to > from ? (start: from, end: to) : null;
  }

  /// Translate a nonempty UTF-16 display selection into exact source text.
  ({int start, int end, String quote})? selection(int start, int end) {
    if (start < 0 || end <= start || end > text.length) return null;
    final sourceStart = _starts[start], sourceEnd = _ends[end - 1];
    return (
      start: sourceStart,
      end: sourceEnd,
      quote: String.fromCharCodes(
        source.runes.skip(sourceStart).take(sourceEnd - sourceStart),
      ),
    );
  }
}
