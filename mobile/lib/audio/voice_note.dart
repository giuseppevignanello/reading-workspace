/// Persist dictated text as literal authored prose in the existing Markdown body.
/// The source quotation and locator are stored separately and are never rewritten.
String voiceNoteBody(String transcript) => transcript.trim().replaceAllMapped(
  RegExp(r'[\\`*{}\[\]()#+.!_<>~\-]'),
  (match) => '\\${match[0]}',
);
