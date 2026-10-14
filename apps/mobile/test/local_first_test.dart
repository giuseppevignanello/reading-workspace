import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/mode.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';

void main() {
  late LocalStore store;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
  });
  tearDown(() async {
    await store.db.close();
  });
  Map<String, dynamic> access() => {
    'active': true,
    'ends_at': DateTime.now()
        .add(const Duration(days: 1))
        .toUtc()
        .toIso8601String(),
  };
  test(
    'anonymous operations export and restart never contact the backend',
    () async {
      var calls = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          calls++;
          throw StateError('Backend must remain unused');
        }),
      );
      final repo = WorkspaceRepository(api, store);
      final bytes = Uint8List.fromList(
        utf8.encode('First café paragraph.\n\nSecond paragraph.'),
      );
      final doc = await repo.importLocal(bytes, 'local.txt');
      await repo.createNote('Keep this', documentId: doc['id']);
      await repo.highlight(doc['id'], 'café', {
        'passage_id': 'p0',
        'start': 6,
        'end': 10,
      });
      await repo.progress(doc['id'], 'p0', 0.5);
      await repo.createCollection('Reading');
      await repo.organize(
        (await store.get('documents', doc['id']))!,
        [(await store.all('collections')).single['id']],
        ['Ideas'],
      );
      await repo.sync();
      await repo.restoreMode();
      expect(repo.mode, WorkspaceMode.local);
      expect(await store.pending(), isEmpty);
      expect(await repo.download(doc['id']), bytes);
      final archive = ZipDecoder().decodeBytes(await store.exportArchive());
      final json = jsonDecode(
        utf8.decode(archive.find('workspace.json')!.content),
      );
      expect(json['notes'].single['body'], 'Keep this');
      expect(json['highlights'].single['selected_text'], 'café');
      expect(json['reading_progress'].single['progress_value'], 0.5);
      expect(json['tags'].single['name'], 'Ideas');
      expect(archive.find('files/${doc['id']}.bin')!.content, bytes);
      expect(calls, 0);
      expect(
        await api.call('me').then((_) => 'bad', onError: (_) => 'blocked'),
        'blocked',
      );
      expect(calls, 0);
    },
  );
  test('local article parsing retains readable text and strips active markup', () {
    final parser = LocalContent();
    final paragraphs = List.generate(
      8,
      (i) =>
          '<p>Reading paragraph $i explains how a local library preserves useful source material and annotations for later reading.</p>',
    ).join();
    final result = parser.parseArticle(
      '<html><head><title>Local reading</title></head><body><article><h1>Local reading</h1>$paragraphs<script>stealSecrets()</script><p><a href="javascript:alert(1)">Unsafe link</a></p></article></body></html>',
      'https://example.com/article',
    );
    expect(result['extracted_text'], contains('Reading paragraph 0'));
    expect(result['extracted_text'], isNot(contains('stealSecrets')));
    for (final passage in result['passages']) {
      for (final link in passage['links']) {
        expect(link['url'].toString().startsWith('http'), true);
      }
    }
  });
  test(
    'EPUB uses spine order and preserves the original zipped file',
    () async {
      final archive = Archive();
      void add(String name, String body) {
        final bytes = utf8.encode(body);
        archive.addFile(ArchiveFile(name, bytes.length, bytes));
      }

      add(
        'META-INF/container.xml',
        '<container><rootfiles><rootfile full-path="OPS/book.opf"/></rootfiles></container>',
      );
      add(
        'OPS/book.opf',
        '<package><metadata><title>My book</title></metadata><manifest><item id="one" href="one.xhtml"/><item id="two" href="two.xhtml"/></manifest><spine><itemref idref="two"/><itemref idref="one"/></spine></package>',
      );
      add('OPS/one.xhtml', '<p>First file</p>');
      add('OPS/two.xhtml', '<p>First in spine</p>');
      final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
      final result = await LocalContent().document(bytes, 'book.epub');
      expect(result['title'], 'My book');
      expect(result['passages'][0]['text'], 'First in spine');
      expect(result['passages'][1]['text'], 'First file');
    },
  );
  test(
    'SQLite identities and workspace UUID survive new repository instances',
    () async {
      await store.put('notes', {'id': -1, 'body': 'A note'});
      final uuid = await store.identity('notes', -1),
          workspace = await store.workspaceId();
      await store.put('notes', {'id': -1, 'body': 'Edited'});
      expect(await LocalStore(store.db).identity('notes', -1), uuid);
      expect(await LocalStore(store.db).workspaceId(), workspace);
    },
  );
  test(
    'account without subscription cannot start migration or enable cloud',
    () async {
      var calls = 0;
      final repo = WorkspaceRepository(
        WorkspaceApi(
          client: MockClient((_) async {
            calls++;
            return http.Response('{}', 200);
          }),
        ),
        store,
      );
      await repo.createNote('Keep local');
      await expectLater(
        repo.upgrade(1, {'active': false, 'ends_at': null}),
        throwsStateError,
      );
      expect(repo.mode, WorkspaceMode.local);
      expect(calls, 0);
      expect((await store.all('notes')).single['body'], 'Keep local');
    },
  );
  test('expired lease disables all background and file transport while preserving notes', () async {
    var calls = 0;
    final repo =
        WorkspaceRepository(
            WorkspaceApi(
              client: MockClient((_) async {
                calls++;
                throw StateError('Network');
              }),
            ),
            store,
          )
          ..mode = WorkspaceMode.synced
          ..entitlement = CloudEntitlement(
            verifiedActive: true,
            endsAt: DateTime.now().subtract(const Duration(seconds: 1)),
          );
    await repo.sync();
    await repo.createNote('Expired but local');
    await expectLater(repo.download(1), throwsStateError);
    expect(calls, 0);
    expect(repo.mode, WorkspaceMode.local);
    expect((await store.all('notes')).single['body'], 'Expired but local');
  });
  test('interrupted migration resumes immutable records then atomically maps relationships', () async {
    var interrupt = true;
    final starts = <String>[];
    final serverRows = <String, Map<String, dynamic>>{};
    late String workspace;
    final api = WorkspaceApi(
      client: MockClient((request) async {
        final path = request.url.path;
        final body = request.body.isEmpty
            ? <String, dynamic>{}
            : Map<String, dynamic>.from(jsonDecode(request.body));
        if (path.endsWith('/migrations')) {
          starts.add(body['id']);
          workspace = body['workspace_id'];
          return http.Response(
            jsonEncode({
              'status': 'uploading',
              'received': serverRows.values
                  .map(
                    (r) => {
                      'entity': r['entity'],
                      'local_id': r['local_id'],
                      'payload_hash': LocalContent.hash(
                        utf8.encode(r['payload_json']),
                      ),
                    },
                  )
                  .toList(),
            }),
            200,
          );
        }
        if (path.endsWith('/records')) {
          for (final row in body['records']) {
            serverRows[row['local_id']] = Map<String, dynamic>.from(row);
          }
          return http.Response('{}', 200);
        }
        if (path.endsWith('/complete')) {
          if (interrupt) {
            throw Exception('Lost connection before acknowledgement');
          }
          final maps = <String, Map<String, int>>{},
              records = <String, Map<String, dynamic>>{};
          for (final row in serverRows.values) {
            final entity = row['entity'];
            final uuid = row['local_id'];
            final id = entity == 'documents' ? 10 : 20;
            (maps[entity] ??= {})[uuid] = id;
          }
          for (final row in serverRows.values) {
            final entity = row['entity'], uuid = row['local_id'];
            final payload = Map<String, dynamic>.from(
              jsonDecode(row['payload_json']),
            );
            if (payload['document_id'] != null) {
              payload['document_id'] =
                  maps['documents']![payload['document_id']];
            }
            (records[entity] ??= {})[uuid] = {
              ...payload,
              'id': maps[entity]![uuid],
              'version': 1,
            };
          }
          return http.Response(
            jsonEncode({
              'status': 'completed',
              'workspace_id': workspace,
              'mappings': maps,
              'records': records,
            }),
            200,
          );
        }
        throw StateError('Unexpected endpoint $path');
      }),
    );
    final repo = WorkspaceRepository(api, store);
    await store.put('documents', {
      'id': -1,
      'title': 'Local',
      'type': 'web_article',
      'captured_at': '2026-10-14T00:00:00Z',
      'extraction_status': 'ready',
      'reading_status': 'unread',
      'archived': false,
      'extracted_text': 'Original source',
      'passages': [
        {'id': 'p0', 'type': 'p', 'text': 'Original source'},
      ],
      'version': 1,
    });
    await repo.createNote('Offline note', documentId: -1);
    final uuid = await store.identity('documents', -1);
    await expectLater(repo.upgrade(1, access()), throwsException);
    expect(repo.mode, WorkspaceMode.migrating);
    expect((await store.all('documents')).single['id'], -1);
    expect(await store.meta('migration_snapshot'), isNotNull);
    interrupt = false;
    await repo.upgrade(1, access());
    expect(starts[0], starts[1]);
    expect(repo.mode, WorkspaceMode.synced);
    expect((await store.all('notes')).single['document_id'], 10);
    expect(await store.identity('documents', 10), uuid);
    expect(await store.meta('migration_snapshot'), isNull);
  });
  test('incomplete cloud acknowledgement never switches modes or drops local originals', () async {
    final api = WorkspaceApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/complete')) {
          return http.Response(
            jsonEncode({
              'status': 'completed',
              'workspace_id': 'wrong',
              'mappings': {},
              'records': {},
            }),
            200,
          );
        }
        return http.Response('{"received":[]}', 200);
      }),
    );
    final repo = WorkspaceRepository(api, store);
    await repo.createNote('Local draft');
    await expectLater(repo.upgrade(1, access()), throwsStateError);
    expect(repo.mode, WorkspaceMode.migrating);
    expect((await store.all('notes')).single['body'], 'Local draft');
  });
  test(
    'an empty workspace can complete migration and enable synced mode',
    () async {
      String? workspace;
      final repo = WorkspaceRepository(
        WorkspaceApi(
          client: MockClient((request) async {
            if (request.url.path.endsWith('/migrations')) {
              workspace = jsonDecode(request.body)['workspace_id'];
              return http.Response('{"received":[]}', 200);
            }
            return http.Response(
              jsonEncode({
                'status': 'completed',
                'workspace_id': workspace,
                'mappings': [],
                'records': [],
              }),
              200,
            );
          }),
        ),
        store,
      );
      await repo.upgrade(1, access());
      expect(repo.mode, WorkspaceMode.synced);
      expect(await store.meta('mode'), 'synced');
    },
  );
  test(
    'a local edit during upload is never discarded by acknowledgement',
    () async {
      String? workspace;
      late WorkspaceRepository repo;
      final api = WorkspaceApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/migrations')) {
            workspace = jsonDecode(request.body)['workspace_id'];
            return http.Response('{"received":[]}', 200);
          }
          if (request.url.path.endsWith('/complete')) {
            final snapshot = jsonDecode(
              (await store.meta('migration_snapshot'))!,
            );
            final row = snapshot['rows'].single;
            await store.put('notes', {
              'id': row['id'],
              'body': 'Concurrent edit',
              'version': 2,
            });
            return http.Response(
              jsonEncode({
                'status': 'completed',
                'workspace_id': workspace,
                'mappings': {
                  'notes': {row['local_id']: 20},
                },
                'records': {
                  'notes': {
                    row['local_id']: {
                      'id': 20,
                      'body': 'Uploaded draft',
                      'version': 1,
                    },
                  },
                },
              }),
              200,
            );
          }
          return http.Response('{}', 200);
        }),
      );
      repo = WorkspaceRepository(api, store);
      await repo.createNote('Uploaded draft');
      await expectLater(repo.upgrade(1, access()), throwsStateError);
      expect((await store.all('notes')).single['body'], 'Concurrent edit');
      expect(repo.mode, WorkspaceMode.migrating);
    },
  );

  test('original file acknowledgement keeps bytes filename and source representation after ID mapping', () async {
    final bytes = Uint8List.fromList(utf8.encode('Keep original source'));
    var files = 0;
    String? workspace;
    final api = WorkspaceApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/migrations')) {
          workspace = jsonDecode(request.body)['workspace_id'];
          return http.Response('{"received":[]}', 200);
        }
        if (request.url.path.contains('/files/')) {
          files++;
          expect(request.body, contains('Keep original source'));
          return http.Response('{}', 200);
        }
        if (request.url.path.endsWith('/complete')) {
          final snapshot = jsonDecode(
            (await store.meta('migration_snapshot'))!,
          );
          final row = snapshot['rows'].single;
          final payload = Map<String, dynamic>.from(
            jsonDecode(row['payload_json']),
          );
          return http.Response(
            jsonEncode({
              'status': 'completed',
              'workspace_id': workspace,
              'mappings': {
                'documents': {row['local_id']: 10},
              },
              'records': {
                'documents': {
                  row['local_id']: {...payload, 'id': 10, 'version': 1},
                },
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    final repo = WorkspaceRepository(api, store);
    final doc = await repo.importLocal(bytes, 'original.txt');
    await repo.upgrade(1, access());
    expect(files, 1);
    expect(await store.cachedFile(10), bytes);
    expect(await store.cachedFile(doc['id']), isNull);
    expect((await store.get('documents', 10))!['filename'], 'original.txt');
    expect(
      (await store.get('documents', 10))!['extracted_text'],
      'Keep original source',
    );
  });
  test('editing cloud reading progress retains its acknowledged version for reconciliation', () async {
    final repo = WorkspaceRepository(WorkspaceApi(), store);
    await store.put('reading_progress', {
      'id': 20,
      'document_id': 10,
      'version': 3,
      'cloud_version': 3,
      'remote_id': 20,
      'progress_value': 0.2,
      'position_data_json': {},
    }, key: 10);
    await repo.progress(10, 'p1', 0.6);
    final progress = await store.get('reading_progress', 10);
    expect(progress!['cloud_version'], 3);
    expect(progress['remote_id'], 20);
    expect(progress['version'], 4);
    expect(progress['local_dirty'], true);
  });
  test('new local records created during an empty migration are preserved and stop acknowledgement', () async {
    String? workspace;
    final repo = WorkspaceRepository(
      WorkspaceApi(
        client: MockClient((request) async {
          if (request.url.path.endsWith('/migrations')) {
            workspace = jsonDecode(request.body)['workspace_id'];
            return http.Response('{"received":[]}', 200);
          }
          await store.put('notes', {
            'id': -9,
            'body': 'Added during upload',
            'version': 1,
          });
          return http.Response(
            jsonEncode({
              'status': 'completed',
              'workspace_id': workspace,
              'mappings': [],
              'records': [],
            }),
            200,
          );
        }),
      ),
      store,
    );
    await expectLater(repo.upgrade(1, access()), throwsStateError);
    expect((await store.all('notes')).single['body'], 'Added during upload');
    expect(repo.mode, WorkspaceMode.migrating);
  });
  test('changed original bytes during upload are preserved and stop file remapping', () async {
    String? workspace;
    int? localId;
    final changed = Uint8List.fromList(utf8.encode('Changed original'));
    final api = WorkspaceApi(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/migrations')) {
          workspace = jsonDecode(request.body)['workspace_id'];
          return http.Response('{"received":[]}', 200);
        }
        if (request.url.path.endsWith('/complete')) {
          final snapshot = jsonDecode(
            (await store.meta('migration_snapshot'))!,
          );
          final row = snapshot['rows'].single;
          await store.file(localId!, changed);
          final payload = jsonDecode(row['payload_json']);
          return http.Response(
            jsonEncode({
              'status': 'completed',
              'workspace_id': workspace,
              'mappings': {
                'documents': {row['local_id']: 10},
              },
              'records': {
                'documents': {
                  row['local_id']: {...payload, 'id': 10, 'version': 1},
                },
              },
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );
    final repo = WorkspaceRepository(api, store);
    localId = (await repo.importLocal(
      Uint8List.fromList(utf8.encode('Original source')),
      'source.txt',
    ))['id'];
    await expectLater(repo.upgrade(1, access()), throwsStateError);
    expect(await store.cachedFile(localId!), changed);
    expect(await store.cachedFile(10), isNull);
    expect(repo.mode, WorkspaceMode.migrating);
  });
}
