import 'dart:convert';

String referenceSignature(Map reference) => jsonEncode([
  reference['title'],
  reference['original_url'],
  reference['content_hash'],
  reference['quoted_text'],
  reference['locator_json']?['passage_id'],
  reference['locator_json']?['start'],
  reference['locator_json']?['end'],
]);

bool legacyNoteMatches(Map reference, Map note) =>
    note['document_id'] != null &&
    note['body'] == reference['note_body'] &&
    note['metadata_json']?['source_reference'] is Map &&
    referenceSignature(note['metadata_json']['source_reference']) ==
        referenceSignature(reference);

Map<String, dynamic>? attachedNote(
  Map reference,
  List<Map<String, dynamic>> notes,
) {
  if (reference['historical_only'] == true) return null;
  final matches = notes.where((n) {
    if (n['metadata_json']?['kind'] == 'draft') return false;
    if (reference['note_key'] != null) {
      return n['metadata_json']?['note_key'] == reference['note_key'];
    }
    return legacyNoteMatches(reference, n);
  }).toList();
  return matches.length == 1 ? matches.single : null;
}

/// Hide only an exact historical auto-appended block; keep stored text intact.
String draftAuthoredBody(Map draft) {
  var body = draft['body'] as String? ?? '';
  for (final ref in draft['metadata_json']?['references'] as List? ?? []) {
    if (ref['note_key'] != null && ref['legacy_embedded'] != true) continue;
    final block =
        '${ref['quoted_text'] ?? ''}\n${ref['note_body']}\n— ${ref['title']}'
            .trim();
    final at = body.lastIndexOf(block);
    if (at >= 0) body = body.replaceRange(at, at + block.length, '');
  }
  return body.trim();
}
