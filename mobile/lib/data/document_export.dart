import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'shared_notes.dart';

/// A read-only projection: never mutates notes, references or source locators.
class DocumentExport {
  final String title;
  final List<({String heading, String body})> sections;

  /// Provenance keyed by section index, separate from authored text.
  final Map<int, String> sectionReferences;
  DocumentExport(
    this.title,
    this.sections, {
    this.sectionReferences = const {},
  });

  factory DocumentExport.build({
    required Map<String, dynamic> document,
    required List<Map<String, dynamic>> documents,
    required List<Map<String, dynamic>> notes,
    required List<Map<String, dynamic>> highlights,
    required bool references,
    bool sourceText = false,
  }) {
    final sections = <({String heading, String body})>[];
    final refs = <int, String>{};
    var referenceNumber = 0;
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
      final position = ref['kind'] == 'external'
          ? ((ref['location'] ?? '').toString().isEmpty
                ? 'External source'
                : ref['location'].toString())
          : page != null
          ? 'Page $page'
          : index >= 0
          ? 'Position ${index + 1}'
          : 'Position ${locator['passage_id'] ?? 'unavailable'}';
      final number = ++referenceNumber;
      refs[sections.length] = [
        'Reference [$number]: ${ref['title'] ?? source?['title'] ?? 'Source'} — $position',
        if ((ref['author'] ?? '').toString().isNotEmpty) '${ref['author']}',
        if ((ref['citation'] ?? '').toString().isNotEmpty) '${ref['citation']}',
        if (locator['start'] != null)
          'Characters ${locator['start']}–${locator['end']} (exclusive end)',
        if (ref['original_url'] != null) '${ref['original_url']}',
        if ((ref['quoted_text'] ?? '').toString().isNotEmpty)
          'Quotation: ${ref['quoted_text']}',
      ].join('\n');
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
    return DocumentExport(
      document['title'] ?? 'Notes',
      sections,
      sectionReferences: refs,
    );
  }

  String text({bool markdown = false}) => [
    '${markdown ? '# ' : ''}$title',
    for (var i = 0; i < sections.length; i++) ...[
      '${markdown ? '## ' : ''}${sections[i].heading}\n\n${sections[i].body}',
      if (sectionReferences[i] case final ref?)
        ref
            .split('\n')
            .map((line) => '${markdown ? '> ' : '  '}$line')
            .join('\n'),
    ],
  ].join('\n\n');

  Future<Uint8List> bytes(String format) async {
    if (format == 'pdf') {
      final font = pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
      );
      final pdf = pw.Document();
      // Bounded lines remain independently pageable, including long quotations.
      List<pw.Widget> paragraphs(String value, {bool reference = false}) => [
        for (final line in value.split('\n'))
          for (final part in _boundedLines(line))
            pw.Padding(
              padding: pw.EdgeInsets.only(left: reference ? 14 : 0, bottom: 3),
              child: pw.Text(
                part.isEmpty ? ' ' : part,
                style: pw.TextStyle(
                  fontSize: reference ? 9 : 11,
                  lineSpacing: 3,
                  color: reference ? PdfColors.grey700 : PdfColors.black,
                ),
              ),
            ),
      ];
      pdf.addPage(
        pw.MultiPage(
          maxPages: 10000,
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(48),
          theme: pw.ThemeData.withFont(base: font),
          footer: (context) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              '${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
          ),
          build: (_) => [
            for (final part in _boundedLines(title))
              pw.Text(part, style: const pw.TextStyle(fontSize: 22)),
            pw.SizedBox(height: 18),
            for (var i = 0; i < sections.length; i++) ...[
              // Reserve room for the heading and the beginning of its body.
              pw.NewPage(freeSpace: 130),
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 12, bottom: 8),
                child: pw.Text(
                  sections[i].heading,
                  style: const pw.TextStyle(fontSize: 14),
                ),
              ),
              ...paragraphs(sections[i].body),
              if (sectionReferences[i] case final ref?) ...[
                pw.NewPage(freeSpace: 80),
                pw.SizedBox(height: 6),
                ...paragraphs(ref, reference: true),
              ],
              pw.SizedBox(height: 10),
            ],
          ],
        ),
      );
      return pdf.save();
    }
    if (format == 'doc') {
      // Word reads Unicode RTF directly; this is not binary Word 97 format.
      final content = StringBuffer(
        r'{\rtf1\ansi\deff0{\fonttbl{\f0 Arial;}}'
        r'{\colortbl;\red80\green80\blue80;}\uc1\f0 ',
      );
      void paragraph(String value, String style) {
        content.write('\\pard$style ');
        content.write(_rtfEscape(value));
        content.write(r'\par ');
      }

      paragraph(title, r'\fs44\b\sa280');
      for (var i = 0; i < sections.length; i++) {
        paragraph(sections[i].heading, r'\fs28\b\sb240\sa120\keepn');
        paragraph(sections[i].body, r'\fs22\b0\sa120');
        if (sectionReferences[i] case final ref?) {
          paragraph(ref, r'\fs18\b0\cf1\li280\sa220');
          content.write(r'\cf0 ');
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
  var start = 0;
  while (start < runes.length) {
    var end = start + 500;
    if (end >= runes.length) {
      end = runes.length;
    } else {
      // Prefer a word boundary; hard-split only unbroken runs. Keep all runes.
      var boundary = end;
      while (boundary > start &&
          String.fromCharCode(runes[boundary - 1]).trim().isNotEmpty) {
        boundary--;
      }
      if (boundary > start) end = boundary;
    }
    yield String.fromCharCodes(runes.sublist(start, end));
    start = end;
  }
}

String _rtfEscape(String value) {
  final result = StringBuffer();
  for (final unit in value.codeUnits) {
    if (unit == 10) {
      result.write(r'\line ');
    } else if (unit == 92 || unit == 123 || unit == 125) {
      result.write('\\${String.fromCharCode(unit)}');
    } else if (unit > 127) {
      result.write('\\u${unit > 32767 ? unit - 65536 : unit}?');
    } else {
      result.writeCharCode(unit);
    }
  }
  return result.toString();
}
