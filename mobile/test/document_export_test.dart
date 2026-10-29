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
        'Reference [1]:',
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
  test(
    'each reference follows its note before the next entry in TXT and MD',
    () {
      for (final markdown in [false, true]) {
        final export = project(true);
        final text = export.text(markdown: markdown);
        expect(
          text.indexOf('My thought'),
          lessThan(text.indexOf('Reference [1]:')),
        );
        expect(
          text.indexOf('Quoted text'),
          lessThan(text.indexOf('Highlight [2]')),
        );
        expect(
          text.indexOf('Highlight [2]'),
          lessThan(text.indexOf('Reference [2]:')),
        );
        expect(text, isNot(contains('\nReferences\n')));
        expect(export.sections, hasLength(2));
        expect(export.sectionReferences.keys, [0, 1]);
        expect(
          text,
          contains(markdown ? '> Reference [1]:' : '  Reference [1]:'),
        );
      }
    },
  );
  test('individual notes and missing provenance retain their bodies', () {
    for (final refs in [false, true]) {
      final export = DocumentExport.build(
        document: note,
        documents: [source],
        notes: [note],
        highlights: [],
        references: refs,
      );
      expect(export.sections.single.body, 'My thought');
      expect(export.sectionReferences.isNotEmpty, refs);
      final unanchored = DocumentExport.build(
        document: {'title': 'Unanchored', 'body': 'Keep me'},
        documents: [],
        notes: [],
        highlights: [],
        references: refs,
      );
      expect(unanchored.text(), contains('Keep me'));
      expect(unanchored.sectionReferences, isEmpty);
    }
  });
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
    expect(
      text.indexOf('My thought'),
      lessThan(text.indexOf('Reference [1]:')),
    );
    expect(
      text.indexOf('Reference [1]:'),
      lessThan(text.indexOf('Historical thought')),
    );
    expect(
      text.indexOf('Historical thought'),
      lessThan(text.indexOf('Reference [2]:')),
    );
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
    expect(word, contains(r'\pard\fs44\b'));
    expect(word, isNot(contains(r'\\pard')));
    expect(word, contains(r'\fs18\b0\cf1\li280'));
    expect(
      word.indexOf('My thought'),
      lessThan(word.indexOf('Reference [1]:')),
    );
    expect(
      word.indexOf('Quoted text'),
      lessThan(word.indexOf('Highlight [2]')),
    );
    final escaped = ascii.decode(
      await DocumentExport('Title', [
        (
          heading: 'Note',
          body:
              r'Literal \ {text}'
              '\nSecond line',
        ),
      ]).bytes('doc'),
    );
    expect(escaped, contains(r'Literal \\ \{text\}\line Second line'));
    expect(word, contains(r'\u232?'));
    expect(word, contains(r'\u-10179?\u-8704?'));
  });
  test('offline PDF supports accents and long notes with multiple pages', () async {
    final export = DocumentExport(
      'Città e perché',
      [
        (
          heading: 'Notes',
          body: List.filled(100, 'A long paragraph è. ' * 30).join('\n'),
        ),
      ],
      sectionReferences: {
        0: 'Reference [1]: Source — Page 12\nQuotation: ${'Long quotation è. ' * 800}',
      },
    );
    final bytes = await export.bytes('pdf');
    expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
    expect(bytes.length, greaterThan(5000));
  });
}
