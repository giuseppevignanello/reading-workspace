import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/document_export.dart';
import 'package:mobile/data/save_document_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('reading_workspace/document_export');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'suggested names strip source extensions and add the export format once',
    () {
      expect(documentExportFileName('Saggio.PDF', 'pdf'), 'Saggio.pdf');
      expect(documentExportFileName('Saggio.epub', 'doc'), 'Saggio.doc');
      expect(documentExportFileName('Caffè 😀.txt', 'md'), 'Caffè _.md');
      expect(documentExportFileName('Capitolo 1.2', 'txt'), 'Capitolo 1_2.txt');
      expect(documentExportFileName(' .pdf ', 'pdf'), 'document.pdf');
    },
  );

  for (final entry in {
    'pdf': 'application/pdf',
    'doc': 'application/rtf',
    'txt': 'text/plain',
    'md': 'text/markdown',
  }.entries) {
    test(
      'Android renamed ${entry.key} destination retains complete content',
      () async {
        final export = DocumentExport('Titolo originale', [
          (heading: 'Note', body: 'La mia nota è conservata.'),
        ]);
        final bytes = await export.bytes(entry.key);
        var saves = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          saves++;
          expect(call.method, 'save');
          expect(call.arguments['fileName'], 'Titolo originale.${entry.key}');
          expect(call.arguments['mimeType'], entry.value);
          expect(call.arguments['bytes'], orderedEquals(bytes));
          // A document-provider URI has no relationship to the suggested title.
          return 'content://documents/document/Nuovo%20titolo.${entry.key}';
        });
        await saveDocumentExport(
          fileName: 'Titolo originale.${entry.key}',
          format: entry.key,
          bytes: bytes,
        );
        expect(saves, 1);
        expect(export.title, 'Titolo originale');
        expect(export.sections.single.body, 'La mia nota è conservata.');
        if (entry.key == 'pdf') {
          expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
        } else if (entry.key == 'doc') {
          expect(ascii.decode(bytes), startsWith(r'{\rtf1'));
        } else {
          expect(utf8.decode(bytes), contains('La mia nota è conservata.'));
        }
      },
    );
  }

  test('workspace ZIP uses the native save bridge with intact bytes', () async {
    final bytes = Uint8List.fromList([80, 75, 3, 4, 0, 255]);
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.arguments['mimeType'], 'application/zip');
      expect(call.arguments['fileName'], 'reading-workspace.zip');
      expect(call.arguments['bytes'], bytes);
      return 'content://documents/renamed-backup.zip';
    });
    await saveDocumentExport(
      fileName: 'reading-workspace.zip',
      format: 'zip',
      bytes: bytes,
    );
  });

  test('cancellation does not retry or save under the original name', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (_) async {
      calls++;
      return null;
    });
    await saveDocumentExport(
      fileName: 'Note.txt',
      format: 'txt',
      bytes: Uint8List.fromList([65]),
    );
    expect(calls, 1);
  });

  test('provider write failures propagate to the export error UI', () async {
    messenger.setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(
        code: 'export_failed',
        message: 'Cannot open destination',
      );
    });
    await expectLater(
      saveDocumentExport(
        fileName: 'Note.txt',
        format: 'txt',
        bytes: Uint8List.fromList([65]),
      ),
      throwsA(isA<PlatformException>()),
    );
  });

  test('empty content is rejected before opening the save picker', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => fail('Picker must not open'),
    );
    await expectLater(
      saveDocumentExport(
        fileName: 'Note.pdf',
        format: 'pdf',
        bytes: Uint8List(0),
      ),
      throwsStateError,
    );
  });
}
