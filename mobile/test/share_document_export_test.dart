import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/document_export.dart';
import 'package:mobile/data/share_document_export.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.fluttercommunity.plus/share');
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temporary;
  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    temporary = await Directory.systemTemp.createTemp('export_test_');
    messenger.setMockMethodCallHandler(paths, (_) async => temporary.path);
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(paths, null);
    debugDefaultTargetPlatformOverride = null;
    await temporary.delete(recursive: true);
  });

  for (final entry in {
    'pdf': 'application/pdf',
    'doc': 'application/rtf',
    'txt': 'text/plain',
    'md': 'text/markdown',
  }.entries) {
    test(
      'shares complete ${entry.key} attachment with name, MIME and popover anchor; dismiss is harmless',
      () async {
        final projection = DocumentExport('Caffè', [
          (heading: 'Note', body: 'Testo originale 😀'),
        ]);
        final bytes = await projection.bytes(entry.key);
        var calls = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls++;
          expect(call.method, 'share');
          final args = call.arguments as Map;
          expect(args['mimeTypes'], [entry.value]);
          final file = File((args['paths'] as List).single as String);
          expect(file.uri.pathSegments.last, 'Caffè.${entry.key}');
          expect(await file.readAsBytes(), bytes);
          expect(args['subject'], 'Caffè');
          expect(args['originWidth'], 1);
          return 'dev.fluttercommunity.plus/share/dismissed';
        });
        await shareDocumentExport(
          fileName: 'Caffè.${entry.key}',
          format: entry.key,
          title: 'Caffè',
          bytes: bytes,
          origin: const Rect.fromLTWH(100, 100, 1, 1),
        );
        expect(calls, 1);
        expect(projection.sections.single.body, 'Testo originale 😀');
      },
    );
  }

  test(
    'empty output and platform failures are propagated without changing input',
    () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (_) async {
        calls++;
        throw PlatformException(code: 'unavailable');
      });
      Future<void> share(Uint8List bytes) => shareDocumentExport(
        fileName: 'Note.txt',
        format: 'txt',
        title: 'Note',
        bytes: bytes,
        origin: const Rect.fromLTWH(100, 100, 1, 1),
      );
      await expectLater(share(Uint8List(0)), throwsStateError);
      expect(calls, 0);
      final bytes = Uint8List.fromList([65, 66]);
      await expectLater(share(bytes), throwsA(isA<PlatformException>()));
      expect(calls, 1);
      expect(bytes, [65, 66]);
    },
  );
}
