import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'save_document_export.dart';

/// Hand only the explicitly generated document to the OS, never its originals.
Future<void> shareDocumentExport({
  required String fileName,
  required String format,
  required String title,
  required Uint8List bytes,
  required Rect origin,
}) async {
  if (bytes.isEmpty) throw StateError('The exported document is empty');
  final mime = documentExportMimeType(format);
  final root = Directory(
    p.join((await getTemporaryDirectory()).path, 'document_shares'),
  );
  await root.create(recursive: true);
  // Keep recent files available to receivers that read after the sheet closes.
  final expiry = DateTime.now().subtract(const Duration(days: 1));
  await for (final entry in root.list(followLinks: false)) {
    if (entry is Directory && (await entry.stat()).modified.isBefore(expiry)) {
      await entry.delete(recursive: true);
    }
  }
  final directory = await root.createTemp('export_');
  final file = File(p.join(directory.path, p.basename(fileName)));
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: mime)],
      title: title,
      subject: title,
      sharePositionOrigin: origin,
    ),
  );
}
