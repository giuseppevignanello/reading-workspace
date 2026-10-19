import 'reader_text.dart';

class _Line {
  final String passage, text;
  final int start, end;
  _Line(this.passage, this.text, this.start, this.end);
}

/// Conservative running-text detection using explicit extracted page boundaries.
/// No source strings are changed, and top/bottom evidence is counted separately.
class RepeatedPageMargins {
  final Map<String, List<SourceTextRange>> headers = {}, footers = {};

  RepeatedPageMargins.detect(List<Map<String, dynamic>> passages) {
    final pages = <int, List<_Line>>{};
    for (final p in passages) {
      final page = p['page'];
      if (page is! int || ['pre', 'code'].contains(p['type'])) continue;
      final text = p['text'] as String;
      var start = 0;
      final lines = pages.putIfAbsent(page, () => []);
      void add(int end, int next) {
        final value = text.substring(start, end).trim();
        if (value.isNotEmpty) {
          lines.add(_Line(p['id'] as String, value, start, next));
        }
        start = next;
      }

      for (final m in RegExp(
        r'\r\n|[\r\n\u0085\u2028\u2029]',
      ).allMatches(text)) {
        add(m.start, m.end);
      }
      add(text.length, text.length);
    }
    // Tiny pages offer insufficient evidence to distinguish margins from body.
    pages.removeWhere((_, lines) => lines.length < 3);
    if (pages.length < 3) return;
    final ordered = pages.keys.toList()..sort();
    void detect(bool top, Map<String, List<SourceTextRange>> output) {
      final candidates = <String, Map<int, List<_Line>>>{};
      for (final number in ordered) {
        final lines = pages[number]!;
        final count = (lines.length * 0.15).floor().clamp(1, 2);
        final edge = top ? lines.take(count) : lines.reversed.take(count);
        for (final line in edge) {
          final key = _key(line.text);
          if (key == null) continue;
          candidates
              .putIfAbsent(key, () => {})
              .putIfAbsent(number, () => [])
              .add(line);
        }
      }
      for (final occurrences in candidates.values) {
        bool repeated(Iterable<int> group) {
          final numbers = group.toList();
          final matches = numbers.where(occurrences.containsKey).length;
          return matches >= 3 && matches / numbers.length >= 0.6;
        }

        final all = repeated(ordered);
        // Alternating left/right running titles need three pages of each parity.
        final parity = <int>{
          if (ordered.length >= 6)
            for (final side in [0, 1])
              if (repeated(ordered.where((n) => n % 2 == side))) side,
        };
        for (final entry in occurrences.entries) {
          if (!all && !parity.contains(entry.key % 2)) continue;
          for (final line in entry.value) {
            output.putIfAbsent(line.passage, () => []).add((
              start: line.start,
              end: line.end,
            ));
          }
        }
      }
    }

    detect(true, headers);
    detect(false, footers);
  }

  List<SourceTextRange> omitted(
    String id, {
    required bool hideHeaders,
    required bool hideFooters,
  }) => [if (hideHeaders) ...?headers[id], if (hideFooters) ...?footers[id]];

  static String? _key(String text) {
    if (text.length > 140 || text.split(RegExp(r'\s+')).length > 18) {
      return null;
    }
    var value = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    // Standalone roman page numbers; ordinary words containing these letters stay literal.
    if (RegExp(r'^[ivxlcdm]{1,8}$').hasMatch(value)) return '#page';
    value = value.replaceAll(RegExp(r'\d+'), '#');
    return value.isEmpty ? null : value;
  }
}
