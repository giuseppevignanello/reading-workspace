import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/local_content.dart';

void main() {
  final paragraphs = List.generate(
    8,
    (i) =>
        '<p>Paragraph $i explains how reading and research preserve useful '
        'source material, quotations and annotations in a personal library.',
  ).join();

  for (final markup in <String, String>{
    'optional closing tags':
        '<!doctype html><html lang="it"><title>Reading</title>'
        '<body><article>$paragraphs</article>',
    'unquoted and boolean attributes':
        '<!doctype html><html lang=it>'
        '<head><title>Reading</title><script defer src=/app.js></script></head>'
        '<body><article class=story>${paragraphs.replaceAll('.', '.</p>')}</article></body></html>',
    'trailing async script attributes':
        '<!doctype html><html lang="it"><head><title>Reading</title>'
        '<script id="analytics" src="https://example.com/script.js" async></script>'
        '</head><body><article>${paragraphs.replaceAll('.', '.</p>')}</article></body></html>',
    'uppercase raw-text closing tags':
        '<HTML lang="it"><HEAD><TITLE>Reading</TITLE>'
        '<SCRIPT>const unrelated = "<p>script content</p>";</SCRIPT></HEAD>'
        '<BODY><ARTICLE>${paragraphs.replaceAll('.', '.</p>')}</ARTICLE></BODY></HTML>',
  }.entries) {
    test('extracts HTML with ${markup.key}', () {
      final content = LocalContent();
      addTearDown(content.sourceClient.close);
      final result = content.parseArticle(
        markup.value,
        'https://example.com/news/story',
      );
      expect(result['title'], 'Reading');
      expect(result['language'], 'it');
      expect(result['extraction_status'], 'ready');
      expect(result['extracted_text'], contains('Paragraph 0 explains'));
      expect(result['extracted_text'], contains('Paragraph 7 explains'));
      expect(result['extracted_text'], isNot(contains('script content')));
    });
  }

  test('preserves Unicode, metadata and safe relative article links', () {
    final content = LocalContent();
    addTearDown(content.sourceClient.close);
    final result = content.parseArticle(
      '<!doctype html><html lang=it><head><title>Lettura e ricerca</title>'
          '<meta name=author content="Una autrice"></head><body>'
          '<nav><a href=/menu>Navigation only</a></nav><article>'
          '$paragraphs<p>Una citazione: caffè 😀 &amp; ricerca '
          '<a href=../reference>Riferimento</a> '
          '<a href="javascript:alert(1)">Unsafe</a></article>'
          '<script>stealSecrets()</script></body></html>',
      'https://example.com/news/story',
    );
    expect(result['author'], 'Una autrice');
    expect(result['extracted_text'], contains('caffè 😀 & ricerca'));
    expect(result['extracted_text'], isNot(contains('Navigation only')));
    expect(result['extracted_text'], isNot(contains('stealSecrets')));
    final links = (result['passages'] as List).expand(
      (p) => p['links'] as List,
    );
    expect(links.single, containsPair('text', 'Riferimento'));
    final link = links.single;
    final passage = (result['passages'] as List).firstWhere(
      (p) => (p['links'] as List).isNotEmpty,
    );
    expect(
      String.fromCharCodes(
        (passage['text'] as String).runes
            .skip(link['start'] as int)
            .take((link['end'] as int) - (link['start'] as int)),
      ),
      'Riferimento',
    );
    expect(
      <String, dynamic>{...link}
        ..remove('start')
        ..remove('end'),
      {'text': 'Riferimento', 'url': 'https://example.com/reference'},
    );
    expect(links.any((l) => l['url'].startsWith('javascript:')), false);
  });

  test('does not treat a script-only page as a readable article', () {
    final content = LocalContent();
    addTearDown(content.sourceClient.close);
    expect(
      () => content.parseArticle(
        '<html><head><title>App</title></head><body><div id=app></div>'
            '<script>const text = "${'private script text ' * 100}";</script></body></html>',
        'https://example.com/app',
      ),
      throwsFormatException,
    );
  });
}
