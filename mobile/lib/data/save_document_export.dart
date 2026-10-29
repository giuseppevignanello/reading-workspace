import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Saves generated content without using the suggested name as a destination.
Future<void> saveDocumentExport({
  required String fileName,
  required String format,
  required Uint8List bytes,
}) async {
  if (bytes.isEmpty) throw StateError('The exported document is empty');
  final mimeType = switch (format) {
    'zip' => 'application/zip',
    'pdf' => 'application/pdf',
    'doc' => 'application/rtf',
    'md' => 'text/markdown',
    'txt' => 'text/plain',
    _ => throw ArgumentError.value(format, 'format'),
  };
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
    dialogTitle: 'Export document',
    fileName: fileName,
    mimeType: mimeType,
    bytes: bytes,
  );
}
