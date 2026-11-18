import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/android_share_receiver.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test(
    'file receipt waits for workspace and retries failed acknowledgement',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var ready = false;
      var failAck = true;
      var imports = 0;
      final errors = <Object>[];
      final receipt = {
        'id': 'delivery',
        'path': '/private/book',
        'filename': 'book.txt',
      };
      final pending = [receipt];
      messenger.setMockMethodCallHandler(AndroidShareReceiver.channel, (
        call,
      ) async {
        if (call.method == 'pending') return [...pending];
        if (failAck) throw PlatformException(code: 'disk');
        pending.clear();
        return null;
      });
      final receiver = AndroidShareReceiver(
        receive: (_) async => throw StateError('File treated as link'),
        receiveFile: (entry) async {
          if (!ready) return false;
          expect(entry, receipt);
          imports++;
          return true;
        },
        onError: errors.add,
      );
      try {
        await receiver.start();
        expect(imports, 0);
        expect(pending, hasLength(1));
        ready = true;
        await receiver.drain();
        expect(pending, hasLength(1));
        expect(errors, hasLength(1));
        failAck = false;
        await receiver.drain();
        expect(imports, 2);
        expect(pending, isEmpty);
      } finally {
        receiver.dispose();
        messenger.setMockMethodCallHandler(AndroidShareReceiver.channel, null);
      }
    },
  );

  test('replayed delivery preserves original, UUID, notes and code-point anchors offline', () async {
    final store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    final client = MockClient(
      (_) async => throw StateError('Transport forbidden'),
    );
    final repo = WorkspaceRepository(WorkspaceApi(client: client), store);
    try {
      final bytes = Uint8List.fromList(utf8.encode('Café 😀 source'));
      final doc = await repo.importLocal(
        bytes,
        'book.TXT',
        deliveryId: 'delivery',
      );
      final id = doc['id'] as int;
      final uuid = await store.identity('documents', id);
      await repo.createNote('Keep', documentId: id);
      await repo.highlight(id, '😀', {
        'passage_id': 'p0',
        'start': 5,
        'end': 6,
      });
      final highlights = await store.all('highlights');
      final replay = await repo.importLocal(
        bytes,
        'book.TXT',
        deliveryId: 'delivery',
      );
      expect(replay['id'], id);
      expect(await store.all('documents'), hasLength(1));
      expect(await store.identity('documents', id), uuid);
      expect(await repo.download(id), bytes);
      expect((await store.all('notes')).single['body'], 'Keep');
      expect(await store.all('highlights'), highlights);
      await repo.importLocal(bytes, 'book.TXT', deliveryId: 'different');
      expect(await store.all('documents'), hasLength(2));
    } finally {
      client.close();
      await store.db.close();
    }
  });

  test('PDF above 20 MiB reaches extraction; above 100 MiB is rejected before saving', () async {
    var extracted = false;
    final content = LocalContent(
      pdfText: (bytes) async {
        extracted = true;
        return [
          {'id': 'page1', 'type': 'p', 'page': 1, 'text': 'Large PDF'},
        ];
      },
    );
    final result = await content.document(
      Uint8List(21 * 1024 * 1024),
      'large.pdf',
    );
    expect(result['extraction_status'], 'ready');
    expect(extracted, isTrue);
    extracted = false;
    final oversized = Uint8List(LocalContent.maxFileBytes + 1);
    await expectLater(
      content.document(oversized, 'too-large.pdf'),
      throwsFormatException,
    );
    expect(extracted, isFalse);
    final store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    final client = MockClient(
      (_) async => throw StateError('Transport forbidden'),
    );
    try {
      final repo = WorkspaceRepository(WorkspaceApi(client: client), store);
      await expectLater(
        repo.importLocal(oversized, 'too-large.pdf'),
        throwsFormatException,
      );
      expect(await store.all('documents'), isEmpty);
    } finally {
      client.close();
      await store.db.close();
    }
  });
}
