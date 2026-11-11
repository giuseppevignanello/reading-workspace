import 'package:flutter/widgets.dart';

import 'messages.dart';

/// Literal UI templates only: never pass user-authored content to this function.
String translate(
  String language,
  String message, [
  List<Object?> args = const [],
]) {
  final index = switch (language) {
    'it' => 0,
    'ca' => 1,
    'es' => 2,
    _ => -1,
  };
  final template = index < 0
      ? englishMessages[message] ?? message
      : messages[message]?[index] ?? message;
  // One pass prevents inserted user content from being treated as a placeholder.
  return template.replaceAllMapped(RegExp(r'\{v(\d+)\}'), (match) {
    final i = int.parse(match[1]!);
    return i < args.length ? '${args[i] ?? ''}' : match[0]!;
  });
}

String tr(
  BuildContext context,
  String message, [
  List<Object?> args = const [],
]) => translate(Localizations.localeOf(context).languageCode, message, args);

/// Translate fixed storage enums at presentation time, retaining storage values.
String statusLabel(BuildContext context, String status) =>
    tr(context, switch (status) {
      'all' => 'All',
      'unread' => 'Unread',
      'reading' => 'Reading',
      'completed' => 'Completed',
      'archived' => 'Archived',
      'queued' => 'Queued',
      'processing' => 'Processing',
      'ready' => 'Ready',
      'failed' => 'Failed',
      'unsupported' => 'Unsupported',
      'partial' => 'Partial',
      'documents' => 'Sources',
      'notes' => 'Notes',
      'highlights' => 'Highlights',
      'collections' => 'Collections',
      'tags' => 'Tags',
      'web_article' => 'Article',
      'text' => 'Text',
      'pdf' => 'PDF',
      'epub' => 'EPUB',
      'mobi' => 'MOBI',
      _ => status,
    });

/// Domain exceptions keep their stable diagnostics; only their UI projection changes.
String errorText(BuildContext context, Object error) {
  final detail = switch (error) {
    StateError e => e.message,
    FormatException e => e.message,
    ArgumentError e => '${e.message}',
    _ => '$error'.replaceFirst(
      RegExp(r'^(Bad state: |FormatException: |Invalid argument\(s\): )'),
      '',
    ),
  };
  return tr(context, detail);
}
