import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/migration.dart';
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
    'opening an installed database retains the workspace without connecting',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'quolivra-installed-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final path = '${folder.path}/reading_local.db';
      final before = await LocalStore.open(0, databasePath: path);
      await before.put('documents', {
        'id': -10,
        'title': 'Existing file',
        'has_file': true,
      });
      final id = await before.identity('documents', -10);
      final bytes = Uint8List.fromList([0, 3, 5, 255]);
      await before.file(-10, bytes);
      await before.put('notes', {
        'id': -11,
        'document_id': -10,
        'body': 'Existing note',
      });
      await before.setMeta('mode', 'synced');
      await before.db.close();

      final after = await LocalStore.open(
        0,
        databasePath: await LocalStore.resolveInstalledPath(path),
      );
      addTearDown(after.db.close);
      final repo = WorkspaceRepository(
        WorkspaceApi(
          origin: 'https://sync.example',
          client: MockClient(
            (_) async => fail('Installed workspace must open offline'),
          ),
        ),
        after,
      );
      await repo.restoreMode();
      await repo.sync();
      expect(await after.identity('documents', -10), id);
      expect(await repo.download(-10), bytes);
      expect((await after.get('notes', -11))?['body'], 'Existing note');
      expect(repo.cloudActive, isFalse);
    },
  );

  test(
    'Premium resumes a snapshot with a large original and preserves local IDs',
    () async {
      final store = await LocalStore.open(
        0,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(store.db.close);
      final original = Uint8List(3 * 1024 * 1024 + 17);
      for (var index = 0; index < original.length; index++) {
        original[index] = (index ^ (index >> 19)) & 255;
      }
      final originalHash = LocalContent.hash(original);
      await store.put('documents', {
        'id': -10,
        'title': 'Local',
        'type': 'text',
        'reading_status': 'reading',
        'extraction_status': 'ready',
        'archived': false,
        'captured_at': '2026-10-19T00:00:00Z',
        'has_file': true,
        'passages': [
          {'id': 'p0', 'type': 'p', 'text': 'Hello 😀'},
        ],
      });
      await store.file(-10, original);
      final uuid = await store.identity('documents', -10);
      await store.put('notes', {
        'id': -11,
        'document_id': -10,
        'body': 'Local note',
      });
      await store.put('highlights', {
        'id': -12,
        'document_id': -10,
        'selected_text': '😀',
        'color': 'yellow',
        'locator_json': {'passage_id': 'p0', 'start': 6, 'end': 7},
      });
      await store.saveReaderPosition(-10, {
        'passage_id': 'p0',
        'fraction': 0.5,
      });
      await store.setMeta('migration_snapshot', 'Legacy pending snapshot');

      final status = {'active': true, 'ends_at': '2099-01-01T00:00:00Z'};
      Map<String, dynamic>? manifest;
      final staged = <Map<String, dynamic>>[];
      var fileUploads = 0;
      var complete = false;
      var changedOnWeb = false;
      final api = WorkspaceApi(
        origin: 'https://sync.example',
        client: MockClient((req) async {
          http.Response response(Object json, [int code = 200]) =>
              http.Response.bytes(utf8.encode(jsonEncode(json)), code);
          final path = req.url.path;
          if (path.endsWith('/auth/login')) {
            expect(req.headers['Authorization'], isNull);
            expect(jsonDecode(req.body)['client'], 'mobile');
            return response({
              'token': 'session',
              'user': {'id': 42, 'entitlement': status},
            });
          }
          expect(req.headers['Authorization'], 'Bearer session');
          if (path.endsWith('/subscription')) return response(status);
          if (path.endsWith('/migrations')) {
            final next = jsonDecode(req.body) as Map<String, dynamic>;
            if (manifest != null && !complete) expect(next, manifest);
            manifest = next;
            return response({
              'id': next['id'],
              'status': 'uploading',
              'received': [
                for (final row in staged)
                  {
                    ...row,
                    if (row['entity'] == 'documents') 'file_hash': originalHash,
                  },
              ],
            });
          }
          if (path.endsWith('/records')) {
            for (final record
                in jsonDecode(utf8.decode(req.bodyBytes))['records'] as List) {
              staged.add({
                ...record as Map<String, dynamic>,
                'payload_hash': LocalContent.hash(
                  utf8.encode(record['payload_json']),
                ),
              });
            }
            return response({});
          }
          if (path.contains('/files/')) {
            final start = latin1.decode(req.bodyBytes).indexOf('\r\n\r\n') + 4;
            expect(start, greaterThan(3));
            expect(
              LocalContent.hash(
                Uint8List.sublistView(
                  req.bodyBytes,
                  start,
                  start + original.length,
                ),
              ),
              originalHash,
            );
            fileUploads++;
            return response({'local_id': uuid, 'file_hash': originalHash});
          }
          final maps = {
            for (final kind in WorkspaceMigrator.entities)
              kind: <String, int>{},
          };
          final records = {
            for (final kind in WorkspaceMigrator.entities)
              kind: <String, Map<String, dynamic>>{},
          };
          for (final (index, row) in staged.indexed) {
            maps[row['entity']]![row['local_id']] = index + 10;
          }
          for (final row in staged) {
            final kind = row['entity'];
            final record = jsonDecode(
              row['payload_json'] as String,
            ) as Map<String, dynamic>;
            records[kind]![row['local_id']] = {
              ...record,
              'id': maps[kind]![row['local_id']],
              'version': changedOnWeb ? 2 : 1,
              'user_id': 42,
              if (kind == 'notes' && changedOnWeb) 'body': 'Edited on the web',
              if (record['document_id'] != null)
                'document_id': maps['documents']![record['document_id']],
            };
          }
          if (path.endsWith('/complete')) {
            if (!complete) return response({'message': 'Interrupted'}, 503);
            return response({
              'status': 'completed',
              'workspace_id': manifest!['workspace_id'],
              'mappings': maps,
              'records': records,
            });
          }
          if (path.endsWith('/sync')) {
            return response({
              'cursor': '2026-10-19T00:00:00Z',
              'next_after_id': null,
              for (final kind in records.keys)
                kind: records[kind]!.values.toList(),
            });
          }
          fail('Unexpected API request: $path');
        }),
      );
      final repo = WorkspaceRepository(api, store);
      await expectLater(
        repo.connectPremium('reader@example.test', 'password'),
        throwsStateError,
      );
      expect(repo.cloudActive, isFalse);
      expect(await store.identity('documents', -10), uuid);
      expect(await store.cachedFile(-10), original);
      expect(await store.meta(WorkspaceMigrator.premiumSnapshot), isNotNull);
      expect(await store.meta('migration_snapshot'), 'Legacy pending snapshot');
      expect(fileUploads, 1);
      complete = true;
      await repo.sync();
      expect(repo.syncError, isNull);
      expect(repo.cloudActive, isTrue);
      expect(fileUploads, 1);
      expect((await store.get('notes', -11))!['document_id'], -10);
      expect((await store.get('highlights', -12))!['locator_json']['start'], 6);
      expect(
        (await store.get('reading_progress', -10))!['progress_value'],
        0.5,
      );
      changedOnWeb = true;
      await repo.sync();
      expect(repo.syncError, isNull);
      expect((await store.get('notes', -11))!['body'], 'Edited on the web');
      expect(await store.cachedFile(-10), original);
      await repo.restoreMode();
      expect(repo.cloudActive, isFalse);
      expect(api.token, isNull);
    },
  );

  test(
    'an inactive account makes no upload and does not bind the workspace',
    () async {
      final store = await LocalStore.open(
        0,
        databasePath: inMemoryDatabasePath,
      );
      addTearDown(store.db.close);
      final requests = <String>[];
      final repo = WorkspaceRepository(
        WorkspaceApi(
          origin: 'https://sync.example',
          client: MockClient((req) async {
            requests.add(req.url.path);
            return http.Response(
              '{"token":"session","user":{"id":42,"entitlement":{"active":false}}}',
              200,
            );
          }),
        ),
        store,
      );
      await expectLater(
        repo.connectPremium('free@example.test', 'password'),
        throwsStateError,
      );
      await repo.sync();
      expect(requests, ['/api/v1/auth/login']);
      expect(await store.meta('premium_binding_v1'), isNull);
      expect(repo.cloudActive, isFalse);
    },
  );
}
