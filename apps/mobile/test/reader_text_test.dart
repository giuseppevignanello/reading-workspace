import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/reader_text.dart';

void main() {
  test('PDFium word-division marker vanishes in the reported phrase', () {
    const expected =
        "has helped convince the world that Etiopians' natural state was starvation";
    for (final division in [
      '\u0002',
      '\u0002\r\n',
      '\u0002\u00a0\u2028\u200b',
      '-\n',
    ]) {
      final source =
          "has helped convince the world that Etiopi${division}ans' natural state was starvation";
      final view = ReaderText(source, reflow: true, pdf: true);
      expect(view.text, expected);
      final start = view.text.indexOf('Etiopians');
      final range = view.selection(start, start + 'Etiopians'.length)!;
      expect(range.quote, 'Etiopi${division}ans');
      expect(range.start, start);
      expect(range.end, start + range.quote.runes.length);
    }
  });

  test(
    'PDF-only marker handling preserves other text and exact Unicode anchors',
    () {
      const source = '😀 Etiopi\u0002ans and co-operate [] □ \ufffd';
      final view = ReaderText(source, pdf: true, reflow: true);
      expect(view.text, '😀 Etiopians and co-operate [] □ \ufffd');
      expect(view.selection(3, 12)!.quote, 'Etiopi\u0002ans');
      expect(view.selection(3, 12)!.start, 2);
      expect(ReaderText(source, reflow: true).text, source);
      expect(ReaderText(source, pdf: true).text, source);
      expect(ReaderText('word\u0002', pdf: true, reflow: true).text, 'word');
    },
  );

  test('reflows physical lines, preserves paragraphs, joins divided words', () {
    final view = ReaderText(
      'An inter\u00adna-\r\ntional text\r\nwraps here.\n \nNext para\u2029Last',
      reflow: true,
    );
    expect(view.text, 'An international text wraps here.\n\nNext para\n\nLast');
    expect(ReaderText('café\u2010\nteria', reflow: true).text, 'caféteria');
  });

  test('ignores Unicode hyphen variants at physical word divisions', () {
    for (final hyphen in [
      '-',
      '\u00ad',
      '\u2010',
      '\u2011',
      '\ufe63',
      '\uff0d',
    ]) {
      for (final lineBreak in ['\n', '\r\n', '\r', '\u0085', '\u2028']) {
        final source = '😀 cafe\u0301$hyphen\u00a0$lineBreak\u200bteria';
        final view = ReaderText(source, reflow: true);
        expect(
          view.text,
          '😀 cafe\u0301teria',
          reason: source.runes.toString(),
        );
        final range = view.selection(3, view.text.length)!;
        expect(range.quote, source.substring(3));
        expect(range.start, 2);
        expect(range.end, source.runes.length);
      }
    }
  });

  test(
    'keeps word divisions across paragraph breaks and genuine punctuation',
    () {
      expect(
        ReaderText('word-\u2029paragraph', reflow: true).text,
        'word-\n\nparagraph',
      );
      expect(
        ReaderText('word-\n\nparagraph', reflow: true).text,
        'word-\n\nparagraph',
      );
      expect(ReaderText('thought—\nnext', reflow: true).text, 'thought— next');
      expect(
        ReaderText('well\u2011known', reflow: true).text,
        'well\u2011known',
      );
      expect(
        ReaderText('word\ufffd\nnext', reflow: true).text,
        'word\ufffd next',
      );
    },
  );

  test('keeps real hyphens, dashes, unknown glyphs and literal brackets', () {
    const source = 'well-known non\u2011breaking — dash [] \ufffd';
    expect(ReaderText(source, reflow: true).text, source);
    expect(ReaderText('a-\n1\n- list', reflow: true).text, 'a- 1 - list');
  });

  test('soft hyphens are hidden even without physical-line reflow', () {
    expect(ReaderText('hy\u00adphen\nline').text, 'hyphen\nline');
    expect(ReaderText('code-\nline').text, 'code-\nline');
  });

  test('display UTF-16 ranges map to exact Unicode source ranges', () {
    const source = '😀 inter\u00adna-\r\ntional\ntext\n\nNext';
    final view = ReaderText(source, reflow: true);
    expect(view.text, '😀 international text\n\nNext');
    final start = view.text.indexOf('international');
    final range = view.selection(start, start + 'international'.length)!;
    expect(range.start, 2);
    expect(range.quote, 'inter\u00adna-\r\ntional');
    expect(
      String.fromCharCodes(
        source.runes.skip(range.start).take(range.end - range.start),
      ),
      range.quote,
    );
    final after = view.selection(
      view.text.indexOf('text'),
      view.text.indexOf('text') + 4,
    )!;
    expect(after.quote, 'text');
    final across = view.selection(start, view.text.indexOf('text') + 4)!;
    expect(across.quote, 'inter\u00adna-\r\ntional\ntext');
    expect(view.selection(0, 2)!.quote, '😀');
    expect(view.selection(0, view.text.length)!.quote, source);
    expect(view.selection(3, 3), isNull);
    expect(view.selection(-1, 4), isNull);
    expect(view.selection(0, 1000), isNull);
  });

  test(
    'selection adjacent to removed characters excludes unselected material',
    () {
      final view = ReaderText('one\u00adtwo-\nthree', reflow: true);
      expect(view.selection(3, 6)!.quote, 'two');
      expect(view.selection(6, 11)!.quote, 'three');
      expect(view.selection(0, 6)!.quote, 'one\u00adtwo');
    },
  );
}
