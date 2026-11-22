import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Strip a known file suffix before sanitizing, then add the chosen format once.
String documentExportFileName(String title, String format) {
  final stem = title.trim().replaceFirst(
    RegExp(r'\.(pdf|epub|mobi|txt|md|docx?|rtf|zip)$', caseSensitive: false),
    '',
  );
  final name = stem
      .replaceAll(RegExp(r'[^\p{L}\p{N} _-]', unicode: true), '_')
      .trim();
  return '${name.isEmpty ? 'document' : name}.$format';
}

/// Saves generated content without using the suggested name as a destination.
Future<void> saveDocumentExport({
  required String fileName,
  required String format,
  required Uint8List bytes,
  String dialogTitle = 'Export document',
}) async {
  if (bytes.isEmpty) throw StateError('The exported document is empty');
  final mimeType = documentExportMimeType(format);
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    // The native bridge writes only to the URI returned by CREATE_DOCUMENT.
    // In particular, it never renames the document after the user's choice.
    await const MethodChannel('reading_workspace/document_export')
        .invokeMethod<String>('save', {
          'fileName': fileName,
          'mimeType': mimeType,
          'bytes': bytes,
        });
    return;
  }
  await FilePicker.saveFile(
    dialogTitle: dialogTitle,
    fileName: fileName,
    mimeType: mimeType,
    bytes: bytes,
  );
}

String documentExportMimeType(String format) => switch (format) {
  'zip' => 'application/zip',
  'pdf' => 'application/pdf',
  'doc' => 'application/rtf',
  'md' => 'text/markdown',
  'txt' => 'text/plain',
  _ => throw ArgumentError.value(format, 'format'),
};
