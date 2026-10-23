import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/document_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final source = <String, dynamic>{
    'id': -1,
    'title': 'Ricerca è 😀',
    'passages': [
      {'id': 'p1', 'page': 12, 'text': 'Original'},
    ],
  };
  final reference = {
    'title': 'Source',
    'quoted_text': 'Quoted text',
    'locator_json': {'passage_id': 'p1', 'start': 3, 'end': 14},
  };
  final note = <String, dynamic>{
    'id': -2,
    'document_id': -1,
    'body': 'My thought',
    'metadata_json': {'note_key': 'key', 'source_reference': reference},
  };
  final highlights = <Map<String, dynamic>>[
    {
      'document_id': -1,
      'selected_text': 'Highlight only',
      'locator_json': {'passage_id': 'p1', 'start': 0, 'end': 3},
    },
    {
      'document_id': -1,
      'selected_text': 'Removed',
      'metadata_json': {'removed': true},
    },
    {'document_id': -99, 'selected_text': 'Other workspace source'},
  ];
  DocumentExport project(bool refs) => DocumentExport.build(
    document: source,
    documents: [source],
    notes: [note],
    highlights: highlights,
    references: refs,
  );

  test('notes-only omits quotations, highlights and provenance', () {
    final text = project(false).text();
    expect(text, contains('My thought'));
    for (final absent in [
      'Quoted text',
      'Highlight only',
      'References',
      'Original',
    ]) {
      expect(text, isNot(contains(absent)));
    }
  });
  test(
    'references include page, code point position and highlight-only entries',
    () {
      final text = project(true).text();
      for (final present in [
        'Note [1]',
        'Highlight [2]',
        'References',
        'Page 12',
        'Characters 3–14',
        'Quoted text',
        'Highlight only',
      ]) {
        expect(text, contains(present));
      }
      expect(text, isNot(contains('Removed')));
      expect(text, isNot(contains('Other workspace source')));
      expect(note['body'], 'My thought');
    },
  );
  test('draft resolves latest attached notes and historical fallbacks', () {
    final draft = <String, dynamic>{
      'title': 'Draft',
      'body': 'Authored',
      'metadata_json': {
        'kind': 'draft',
        'references': [
          {...reference, 'note_key': 'key', 'note_body': 'Old thought'},
          {
            ...reference,
            'historical_only': true,
            'note_body': 'Historical thought',
          },
        ],
      },
    };
    final text = DocumentExport.build(
      document: draft,
      documents: [source],
      notes: [note],
      highlights: highlights,
      references: true,
    ).text();
    expect(text, contains('Authored'));
    expect(text, contains('My thought'));
    expect(text, contains('Historical thought'));
    expect(text, isNot(contains('Old thought')));
    expect(text, isNot(contains('Highlight only')));
  });
  test('UTF-8 text/Markdown and escaped Unicode Word output', () async {
    expect(
      utf8.decode(await project(true).bytes('md')),
      startsWith('# Ricerca è 😀'),
    );
    expect(
      utf8.decode(await project(false).bytes('txt')),
      contains('My thought'),
    );
    final word = ascii.decode(await project(true).bytes('doc'));
    expect(word, startsWith(r'{\rtf1'));
    expect(word, contains(r'\u232?'));
    expect(word, contains(r'\u-10179?\u-8704?'));
  });
  test(
    'offline PDF supports accents and long notes with multiple pages',
    () async {
      final export = DocumentExport('Città e perché', [
        (
          heading: 'Notes',
          body: List.filled(100, 'A long paragraph è. ' * 30).join('\n'),
        ),
      ]);
      final bytes = await export.bytes('pdf');
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(bytes.length, greaterThan(5000));
    },
  );
}
