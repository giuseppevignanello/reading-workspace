import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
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
  WorkspaceRepository premium(WorkspaceApi api) {
    api.backendEnabled = true;
    return WorkspaceRepository(api, store)
      ..mode = WorkspaceMode.synced
      ..entitlement = CloudEntitlement(
        verifiedActive: true,
        endsAt: DateTime.now().add(const Duration(days: 1)),
      );
  }

  Future<void> legacy(
    String type,
    String entity,
    Map<String, dynamic> record,
    Map<String, dynamic> payload,
  ) async {
    await store.stage(entity, record, {
      'id': '$type-${record['id']}',
      'type': type,
      'entity': entity,
      'local_id': record['id'],
      'payload': jsonEncode(payload),
      'created_at': 1,
    });
  }

  Map<String, dynamic> access() => {
    'active': true,
    'ends_at': DateTime.now().add(const Duration(days: 1)).toIso8601String(),
  };
  Map<String, dynamic> snapshot({
    List<Map<String, dynamic>> documents = const [],
    List<Map<String, dynamic>> notes = const [],
  }) => {
    'cursor': '2026-10-14T12:00:00Z',
    'documents': documents,
    'notes': notes,
    'highlights': [],
    'reading_progress': [],
    'collections': [],
    'tags': [],
  };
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
  test('capture acknowledgement remaps dependent offline notes', () async {
    final docs = <Map<String, dynamic>>[], notes = <Map<String, dynamic>>[];
    final calls = <Map<String, dynamic>>[];
    final api = WorkspaceApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/subscription')) {
          return http.Response(jsonEncode(access()), 200);
        }
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode(snapshot(documents: docs, notes: notes)),
            200,
          );
        }
        final operation = Map<String, dynamic>.from(
          jsonDecode(request.body)['operations'][0],
        );
        calls.add(operation);
        final payload = Map<String, dynamic>.from(operation['payload']);
        Map<String, dynamic> result;
        if (operation['type'] == 'capture') {
          result = {
            'id': 10,
            'title': 'Saved',
            'original_url': payload['url'],
            'version': 1,
          };
          docs.add(result);
        } else {
          expect(payload['document_id'], 10);
          result = {'id': 20, ...payload, 'version': 1};
          notes.add(result);
        }
        return http.Response(
          jsonEncode({
            'results': [
              {'id': operation['id'], 'result': result},
            ],
          }),
          200,
        );
      }),
    );
    final repo = premium(api);
    final local = {'id': -1, 'title': 'Saved', 'version': 1};
    await legacy('capture', 'documents', local, {
      'url': 'https://example.com/a',
    });
    await legacy(
      'create_note',
      'notes',
      {'id': -2, 'body': 'Offline idea', 'document_id': -1, 'version': 1},
      {'body': 'Offline idea', 'document_id': -1},
    );
    await repo.sync();
    expect(await store.pending(), isEmpty);
    expect((await store.all('documents')).single['id'], 10);
    expect((await store.all('notes')).single['document_id'], 10);
    expect(calls.length, 2);
  });
  test(
    'conflicting notes preserve the pending draft and server version',
    () async {
      final server = {'id': 1, 'body': 'Server edit', 'version': 2};
      final api = WorkspaceApi(
        client: MockClient(
          (request) async => request.url.path.endsWith('/subscription')
              ? http.Response(jsonEncode(access()), 200)
              : request.method == 'GET'
              ? http.Response(jsonEncode(snapshot(notes: [server])), 200)
              : http.Response(
                  jsonEncode({'message': 'Conflict', 'current': server}),
                  409,
                ),
        ),
      );
      final repo = premium(api);
      await store.put('notes', {'id': 1, 'body': 'Original', 'version': 1});
      await legacy(
        'update_note',
        'notes',
        {'id': 1, 'body': 'My pending draft', 'version': 2},
        {'entity_id': 1, 'version': 1, 'body': 'My pending draft'},
      );
      await repo.sync();
      final pending = (await store.pending()).single;
      expect(jsonDecode(pending['payload'])['body'], 'My pending draft');
      expect(jsonDecode(pending['current'])['body'], 'Server edit');
      expect((await store.get('notes', 1))!['body'], 'My pending draft');
    },
  );
  test('retry uses the same operation id', () async {
    final ids = <String>[];
    final api = WorkspaceApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/subscription')) {
          return http.Response(jsonEncode(access()), 200);
        }
        if (request.method == 'GET') {
          return http.Response(jsonEncode(snapshot()), 200);
        }
        ids.add(jsonDecode(request.body)['operations'][0]['id']);
        throw Exception('temporary');
      }),
    );
    final repo = premium(api);
    await legacy(
      'create_note',
      'notes',
      {'id': -1, 'body': 'Keep this', 'version': 1},
      {'body': 'Keep this'},
    );
    await repo.sync();
    await repo.sync();
    expect(ids.length, 2);
    expect(ids[0], ids[1]);
  });

  test('sync advances its cursor only after all pages succeed', () async {
    bool fail = true;
    final api = WorkspaceApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/subscription')) {
          return http.Response(jsonEncode(access()), 200);
        }
        if (request.url.queryParameters['page'] == '2' && fail) {
          throw Exception('interrupted second page');
        }
        final page = request.url.queryParameters['page'] == '2' ? 2 : 1;
        return http.Response(
          jsonEncode({
            ...snapshot(
              notes: [
                {'id': page, 'body': 'Page $page', 'version': 1},
              ],
            ),
            'page': page,
            'last_page': 2,
          }),
          200,
        );
      }),
    );
    final repo = premium(api);
    await repo.sync();
    expect(await store.meta('sync_cursor'), isNull);
    expect((await store.all('notes')).length, 1);
    fail = false;
    await repo.sync();
    expect((await store.all('notes')).length, 2);
    expect(await store.meta('sync_cursor'), '2026-10-14T12:00:00Z');
  });
  test(
    'incoming deletion removes cached source and local search result',
    () async {
      await store.put('documents', {
        'id': 1,
        'title': 'Deleted reading source',
      });
      final api = WorkspaceApi(
        client: MockClient(
          (request) async => request.url.path.endsWith('/subscription')
              ? http.Response(jsonEncode(access()), 200)
              : http.Response(
                  jsonEncode(
                    snapshot(
                      documents: [
                        {'id': 1, 'deleted_at': '2026-10-14T12:00:00Z'},
                      ],
                    ),
                  ),
                  200,
                ),
        ),
      );
      await premium(api).sync();
      expect(await store.get('documents', 1), isNull);
      expect(await store.search('Deleted'), isEmpty);
    },
  );
}
