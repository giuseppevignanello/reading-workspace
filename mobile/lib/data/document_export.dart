import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;

import 'shared_notes.dart';

/// A read-only projection: never mutates notes, references or source locators.
class DocumentExport {
  final String title;
  final List<({String heading, String body})> sections;
  DocumentExport(this.title, this.sections);

  factory DocumentExport.build({
    required Map<String, dynamic> document,
    required List<Map<String, dynamic>> documents,
    required List<Map<String, dynamic>> notes,
    required List<Map<String, dynamic>> highlights,
    required bool references,
    bool sourceText = false,
  }) {
    final sections = <({String heading, String body})>[];
    final refs = <String>[];
    String reference(Map ref, [dynamic sourceId]) {
      final candidates = documents
          .where(
            (d) => sourceId != null
                ? d['id'] == sourceId
                : ref['content_hash'] != null &&
                      d['content_hash'] == ref['content_hash'],
          )
          .toList();
      final source = candidates.length == 1 ? candidates.single : null;
      final locator = ref['locator_json'] as Map? ?? {};
      final passages = source?['passages'] as List? ?? [];
      final index = passages.indexWhere(
        (p) => p['id'] == locator['passage_id'],
      );
      final page = index < 0 ? null : passages[index]['page'];
      final position = page != null
          ? 'Page $page'
          : index >= 0
          ? 'Position ${index + 1}'
          : 'Position ${locator['passage_id'] ?? 'unavailable'}';
      final number = refs.length + 1;
      refs.add(
        [
          '[$number] ${ref['title'] ?? source?['title'] ?? 'Source'} — $position',
          if (locator['start'] != null)
            'Characters ${locator['start']}–${locator['end']} (exclusive end)',
          if (ref['original_url'] != null) '${ref['original_url']}',
          if ((ref['quoted_text'] ?? '').toString().isNotEmpty)
            'Quotation: ${ref['quoted_text']}',
        ].join('\n'),
      );
      return ' [$number]';
    }

    final draft = document['metadata_json']?['kind'] == 'draft';
    if (draft) {
      sections.add((heading: 'Document', body: draftAuthoredBody(document)));
      for (final ref
          in document['metadata_json']?['references'] as List? ?? []) {
        final note = attachedNote(ref as Map, notes);
        final provenance =
            note?['metadata_json']?['source_reference'] as Map? ?? ref;
        sections.add((
          heading:
              'Note${references ? reference(provenance, note?['document_id']) : ''}',
          body: (note?['body'] ?? ref['note_body'] ?? '').toString(),
        ));
      }
    } else if (document.containsKey('body')) {
      final ref = document['metadata_json']?['source_reference'] as Map?;
      sections.add((
        heading:
            'Note${references && ref != null ? reference(ref, document['document_id']) : ''}',
        body: document['body'] ?? '',
      ));
    } else {
      if (sourceText) {
        for (final p in document['passages'] as List? ?? []) {
          sections.add((
            heading: p['page'] != null ? 'Page ${p['page']}' : 'Source text',
            body: p['text'] ?? '',
          ));
        }
      }
      for (final note in notes.where(
        (n) => n['document_id'] == document['id'],
      )) {
        final ref = note['metadata_json']?['source_reference'] as Map?;
        sections.add((
          heading:
              'Note${references && ref != null ? reference(ref, document['id']) : ''}',
          body: note['body'] ?? '',
        ));
      }
      if (references) {
        for (final h in highlights.where(
          (h) =>
              h['document_id'] == document['id'] &&
              h['metadata_json']?['removed'] != true &&
              h['deleted_at'] == null,
        )) {
          final marker = reference({
            'title': document['title'],
            'original_url': document['original_url'],
            'quoted_text': h['selected_text'],
            'locator_json': h['locator_json'],
          }, document['id']);
          sections.add((
            heading: 'Highlight$marker',
            body: h['note_text'] ?? '',
          ));
        }
      }
    }
    if (refs.isNotEmpty) {
      sections.add((heading: 'References', body: refs.join('\n\n')));
    }
    return DocumentExport(document['title'] ?? 'Notes', sections);
  }

  String text({bool markdown = false}) => [
    '${markdown ? '# ' : ''}$title',
    for (final s in sections)
      '${markdown ? '## ' : ''}${s.heading}\n\n${s.body}',
  ].join('\n\n');

  Future<Uint8List> bytes(String format) async {
    if (format == 'pdf') {
      final font = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      );
      final pdf = pw.Document();
      // Individual lines can flow across pages, including very long quotations.
      final lines = text().split('\n');
      pdf.addPage(
        pw.MultiPage(
          maxPages: 10000,
          theme: pw.ThemeData.withFont(base: font),
          build: (_) => [
            for (final line in lines)
              for (final part in _boundedLines(line))
                pw.Text(
                  part.isEmpty ? ' ' : part,
                  style: const pw.TextStyle(fontSize: 11),
                ),
          ],
        ),
      );
      return pdf.save();
    }
    if (format == 'doc') {
      // Word reads Unicode RTF directly; this is not binary Word 97 format.
      final content = StringBuffer(
        r'{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}\uc1\f0\fs22 ',
      );
      for (final unit in text().codeUnits) {
        if (unit == 10) {
          content.write(r'\par ');
        } else if (unit == 92 || unit == 123 || unit == 125) {
          content.write('\\${String.fromCharCode(unit)}');
        } else if (unit > 127) {
          content.write('\\u${unit > 32767 ? unit - 65536 : unit}?');
        } else {
          content.writeCharCode(unit);
        }
      }
      content.write('}');
      return Uint8List.fromList(ascii.encode(content.toString()));
    }
    return Uint8List.fromList(utf8.encode(text(markdown: format == 'md')));
  }
}

Iterable<String> _boundedLines(String line) sync* {
  final runes = line.runes.toList();
  if (runes.isEmpty) yield '';
  // Bound unbroken paragraphs so a single PDF widget always fits one page.
  for (var i = 0; i < runes.length; i += 500) {
    yield String.fromCharCodes(runes.skip(i).take(500));
  }
}
