import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/mode.dart';
import 'package:mobile/data/local_content.dart';

void main() {
  late LocalStore store;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    store = await LocalStore.open(1, databasePath: inMemoryDatabasePath);
  });
  tearDown(() async {
    await store.db.close();
  });
  test('offline capture is durable before any network request', () async {
    final api = WorkspaceApi(
      client: MockClient((_) async => throw Exception('offline')),
    );
    final repo = WorkspaceRepository(
      api,
      store,
      content: LocalContent(
        sourceClient: MockClient((_) async => throw Exception('offline')),
      ),
    );
    final doc = await repo.capture('https://example.com/article');
    expect(doc['extraction_status'], 'failed');
    expect((await store.all('documents')).length, 1);
    expect(await store.pending(), isEmpty);
    await repo.sync();
    expect(await store.pending(), isEmpty);
    expect(
      (await store.all('documents')).single['original_url'],
      'https://example.com/article',
    );
    expect(repo.syncError, isNull);
  });
  test(
    'record and operation staging roll back together on database error',
    () async {
      final op = {
        'id': 'duplicate',
        'type': 'create_note',
        'entity': 'notes',
        'local_id': -1,
        'payload': '{}',
        'created_at': 1,
      };
      await store.stage('notes', {'id': -1, 'body': 'Original'}, op);
      await expectLater(
        store.stage('notes', {'id': -1, 'body': 'Lost update'}, op),
        throwsA(isA<DatabaseException>()),
      );
      expect((await store.get('notes', -1))!['body'], 'Original');
    },
  );
  test(
    'local full-text search includes notes and Unicode source text',
    () async {
      await store.put('notes', {
        'id': 1,
        'body': 'A valuable idea about reading',
      });
      await store.put('documents', {
        'id': 2,
        'title': 'Lectura',
        'extracted_text': 'Información útil',
      });
      expect((await store.search('valuable')).single['entity'], 'notes');
      expect((await store.search('Información')).single['entity'], 'documents');
    },
  );
  test(
    'saved cloud modes cannot activate transport or change local data',
    () async {
      var calls = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          calls++;
          throw StateError('Backend forbidden');
        }),
      )..backendEnabled = true;
      final repo = WorkspaceRepository(api, store);
      await store.put('notes', {'id': 9, 'body': 'Keep this', 'version': 3});
      await store.setMeta('mode', 'synced');
      await store.setMeta(
        'entitlement',
        jsonEncode({'active': true, 'ends_at': '2099-01-01T00:00:00Z'}),
      );
      await store.setMeta('migration_snapshot', 'original immutable snapshot');
      await repo.restoreMode();
      expect(repo.mode, WorkspaceMode.local);
      expect(repo.cloudActive, false);
      expect(api.backendEnabled, false);
      await repo.sync();
      await expectLater(repo.upgrade(1, {'active': true}), throwsStateError);
      api.backendEnabled = true;
      await expectLater(api.call('me'), throwsStateError);
      await expectLater(api.file(1), throwsStateError);
      await expectLater(api.upload('/absent.txt'), throwsStateError);
      await expectLater(
        api.uploadBytes('documents', Uint8List(0), 'x.txt'),
        throwsStateError,
      );
      expect(calls, 0);
      expect((await store.get('notes', 9))!['body'], 'Keep this');
      expect(
        await store.meta('migration_snapshot'),
        'original immutable snapshot',
      );
      api.client.close();
    },
  );
}
