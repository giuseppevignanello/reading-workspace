import '../widgets/reader_text.dart';

/// All bounds address unchanged source Unicode code points; native ranges are
/// UTF-16 offsets within [text]. Never persist engine offsets as source offsets.
class SpeechChunk {
  final String passageId;
  final ReaderText display;
  final int displayStart, displayEnd;
  const SpeechChunk(
    this.passageId,
    this.display,
    this.displayStart,
    this.displayEnd,
  );
  String get text => display.text.substring(displayStart, displayEnd);
  ({int start, int end, String quote}) get source =>
      display.selection(displayStart, displayEnd)!;
  ({int start, int end, String quote})? range(int start, int end) {
    if (start < 0 || end <= start || end > text.length) return null;
    return display.selection(displayStart + start, displayStart + end);
  }
}

/// Conservative sentence groups, bounded below Android's utterance ceiling.
/// Abbreviations/decimals are kept together. No guessed pronunciation rewriting.
List<SpeechChunk> speechChunks(
  String passageId,
  ReaderText display, {
  int maxChars = 1800,
}) {
  if (maxChars < 32 || maxChars > 1800) throw ArgumentError.value(maxChars);
  final result = <SpeechChunk>[];
  final text = display.text;
  var start = 0;
  void add(int end) {
    var left = start, right = end;
    while (left < right && text[left].trim().isEmpty) {
      left++;
    }
    while (right > left && text[right - 1].trim().isEmpty) {
      right--;
    }
    if (right > left) result.add(SpeechChunk(passageId, display, left, right));
    start = end;
  }

  const abbreviations = {
    'mr',
    'mrs',
    'ms',
    'dr',
    'prof',
    'sr',
    'sra',
    'srta',
    'sig',
    'sig.ra',
    'etc',
    'e.g',
    'i.e',
    'p',
    'pp',
    'vol',
    'fig',
    'vs',
  };
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    if (i - start >= maxChars * 5 ~/ 6 && char.trim().isEmpty) {
      add(i + 1);
      continue;
    }
    // Hard bound for pathological unbroken strings; never cut a surrogate pair.
    if (i - start >= maxChars) {
      final unit = text.codeUnitAt(i);
      if (unit < 0xdc00 || unit > 0xdfff) add(i);
    }
    if (char == '\n') {
      add(i + 1);
      continue;
    }
    if (!'.!?…。！？'.contains(char)) continue;
    if (char == '.') {
      final prefix = text.substring(start, i);
      final word = RegExp(
        r'([\p{L}.]+)$',
        unicode: true,
      ).firstMatch(prefix)?[1]?.toLowerCase();
      if (word != null &&
          (abbreviations.contains(word) || word.runes.length == 1)) {
        continue;
      }
      if (i > 0 &&
          i + 1 < text.length &&
          RegExp(r'\d').hasMatch(text[i - 1]) &&
          RegExp(r'\d').hasMatch(text[i + 1])) {
        continue;
      }
    }
    var end = i + 1;
    while (end < text.length && '”’"\')]}'.contains(text[end])) {
      end++;
    }
    if (end == text.length || text[end].trim().isEmpty) {
      add(end);
      i = end - 1;
    }
  }
  add(text.length);
  return result;
}
