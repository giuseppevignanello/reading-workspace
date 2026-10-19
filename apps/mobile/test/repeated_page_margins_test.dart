import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/reader_text.dart';
import 'package:mobile/widgets/repeated_page_margins.dart';

List<Map<String, dynamic>> book({int count = 6}) => List.generate(
  count,
  (i) => {
    'id': 'p$i',
    'page': i + 1,
    'type': 'p',
    'text':
        'Running title\r\n😀 Body ${String.fromCharCode(65 + i)} inter\u00adna-\r\ntional\r\nAnother unique ${String.fromCharCode(97 + i)} line\r\nPage ${i + 1} of $count',
  },
);

void main() {
  test(
    'independent header/footer omission retains exact Unicode provenance',
    () {
      final pages = book();
      final detector = RepeatedPageMargins.detect(pages);
      final raw = pages[0]['text'] as String;
      ReaderText view(bool header, bool footer) => ReaderText(
        raw,
        pdf: true,
        reflow: true,
        omitted: detector.omitted(
          'p0',
          hideHeaders: header,
          hideFooters: footer,
        ),
      );
      expect(view(false, false).text, contains('Running title'));
      expect(view(true, false).text, startsWith('😀 Body A international'));
      expect(view(true, false).text, endsWith('Page 1 of 6'));
      expect(view(false, true).text, startsWith('Running title'));
      expect(view(false, true).text, isNot(contains('Page 1')));
      final clean = view(true, true);
      expect(clean.text, '😀 Body A international Another unique a line');
      final start = clean.text.indexOf('international');
      final range = clean.selection(start, start + 13)!;
      expect(range.quote, 'inter\u00adna-\r\ntional');
      expect(
        String.fromCharCodes(
          raw.runes.skip(range.start).take(range.end - range.start),
        ),
        range.quote,
      );
      expect(clean.selection(0, 2)!.quote, '😀');
      expect(raw, pages[0]['text']);
      expect(view(false, false).text, endsWith('Page 1 of 6'));
    },
  );

  test('recognizes alternating running titles and retains unique footnotes', () {
    final pages = book();
    for (var i = 0; i < pages.length; i++) {
      pages[i]['text'] =
          '${i.isEven ? 'Book title' : 'Chapter title'}\nUnique prose ${String.fromCharCode(65 + i)}\nMore text\nFootnote ${String.fromCharCode(65 + i)} with a unique reference';
    }
    final detector = RepeatedPageMargins.detect(pages);
    for (var i = 0; i < pages.length; i++) {
      expect(detector.headers['p$i'], isNotEmpty);
      expect(detector.footers['p$i'], isNull);
    }
  });

  test('requires page boundaries and three repeated pages, ignores body repetition', () {
    final pages = book(count: 2);
    expect(RepeatedPageMargins.detect(pages).headers, isEmpty);
    final unpaged = book();
    for (final p in unpaged) {
      p.remove('page');
    }
    expect(RepeatedPageMargins.detect(unpaged).headers, isEmpty);
    final unique = book();
    for (var i = 0; i < unique.length; i++) {
      unique[i]['text'] =
          'Unique ${String.fromCharCode(65 + i)}\nRepeated body sentence\nLast ${String.fromCharCode(97 + i)}';
    }
    final detector = RepeatedPageMargins.detect(unique);
    expect(detector.headers, isEmpty);
    expect(detector.footers, isEmpty);
  });

  test('counts distinct pages rather than repeated passages on one page', () {
    final pages = book();
    for (final p in pages) {
      p['page'] = 1;
    }
    expect(RepeatedPageMargins.detect(pages).headers, isEmpty);
  });

  test('groups fragmented pages, handles Unicode breaks, keeps code and long references', () {
    final pages = <Map<String, dynamic>>[];
    for (var i = 1; i <= 3; i++) {
      pages.addAll([
        {'id': 'h$i', 'page': i, 'type': 'p', 'text': 'Repeated heading\u2028'},
        {
          'id': 'b$i',
          'page': i,
          'type': 'p',
          'text':
              'Body ${String.fromCharCode(65 + i)}\u0085Another line\u2028${'Long reference retained ' * 10}',
        },
        {'id': 'f$i', 'page': i, 'type': 'p', 'text': '- $i -'},
      ]);
    }
    final detector = RepeatedPageMargins.detect(pages);
    expect(detector.headers['h1'], isNotEmpty);
    expect(detector.footers['f1'], isNotEmpty);
    expect(detector.footers['b1'], isNull);
    final code = book();
    for (final p in code) {
      p['type'] = 'code';
    }
    expect(RepeatedPageMargins.detect(code).headers, isEmpty);
  });
}
