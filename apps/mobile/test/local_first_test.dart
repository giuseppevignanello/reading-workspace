import 'dart:convert';
import 'dart:io';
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
import 'package:mobile/data/shared_notes.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/data/reading_preferences.dart';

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
  test('global reading preferences survive reopen independently without dirtying sources or sync', () async {
    final directory = await Directory.systemTemp.createTemp(
      'reader-preferences-',
    );
    final path = '${directory.path}/reader.db';
    var disk = await LocalStore.open(0, databasePath: path);
    try {
      expect((await ReadingPreferences.load(disk)).hideHeaders, isFalse);
      expect((await ReadingPreferences.load(disk)).hideFooters, isFalse);
      await disk.put('documents', {
        'id': -1,
        'title': 'Original',
        'passages': [
          {'id': 'p0', 'text': 'Exact source'},
        ],
      });
      final before = await disk.get('documents', -1);
      await disk.setMeta(ReadingPreferences.headersKey, 'true');
      await disk.setMeta(ReadingPreferences.footersKey, 'true');
      await disk.setMeta(ReadingPreferences.headersKey, 'false');
      await disk.db.close();
      disk = await LocalStore.open(0, databasePath: path);
      final settings = await ReadingPreferences.load(disk);
      expect(settings.hideHeaders, isFalse);
      expect(settings.hideFooters, isTrue);
      expect(await disk.get('documents', -1), before);
      expect(await disk.meta('dirty'), isNull);
      expect(await disk.db.query('outbox'), isEmpty);
    } finally {
      await disk.db.close();
      await directory.delete(recursive: true);
    }
  });

  test('device reading checkpoint survives a database reopen without changing source, progress or sync state', () async {
    final directory = await Directory.systemTemp.createTemp(
      'reading-checkpoint-',
    );
    final path = '${directory.path}/reader.db';
    var disk = await LocalStore.open(0, databasePath: path);
    try {
      await disk.put('documents', {
        'id': -1,
        'title': 'Original',
        'passages': [
          {'id': 'p0', 'text': 'Unchanged'},
        ],
      });
      await disk.put('reading_progress', {
        'id': -1,
        'document_id': -1,
        'version': 4,
        'progress_value': 1,
      });
      final source = await disk.get('documents', -1);
      final progress = await disk.get('reading_progress', -1);
      await disk.setActiveReader(-1);
      await disk.saveReaderPosition(-1, {'passage_id': 'p0', 'fraction': 0.42});
      await disk.db.close();
      disk = await LocalStore.open(0, databasePath: path);
      expect(await disk.readerPosition(-1), {
        'passage_id': 'p0',
        'fraction': 0.42,
      });
      expect(await disk.activeReader(), source);
      expect(await disk.get('documents', -1), source);
      expect(await disk.get('reading_progress', -1), progress);
      expect(await disk.meta('dirty'), isNull);
      expect(await disk.pending(), isEmpty);
      final uuid = await disk.identity('documents', -1);
      await disk.setMeta('reader_position:$uuid', 'invalid json');
      expect(await disk.readerPosition(-1), isNull);
      await disk.setMeta(
        'reader_position:$uuid',
        '{"passage_id":"p0","fraction":99}',
      );
      expect((await disk.readerPosition(-1))!['fraction'], 1.0);
    } finally {
      await disk.db.close();
      await directory.delete(recursive: true);
    }
  });

  test('deleted or malformed active readers fall back without changing other sources', () async {
    await store.put('documents', {'id': -1, 'title': 'Retained'});
    await store.setMeta('active_reader', 'invalid identity');
    expect(await store.activeReader(), isNull);
    expect(await store.meta('active_reader'), isNull);
    await store.setActiveReader(-1);
    await store.put('documents', {'id': -1, 'deleted_at': '2026-10-19'});
    expect(await store.activeReader(), isNull);
    expect(await store.meta('active_reader'), isNull);
  });

  test('highlight toggle retains linked notes and source originals without transport', () async {
    final api = WorkspaceApi(
      client: MockClient((_) async => throw StateError('No backend')),
    );
    final repo = WorkspaceRepository(api, store);
    final bytes = Uint8List.fromList(utf8.encode('😀 café source'));
    final doc = await repo.importLocal(bytes, 'source.txt');
    final locator = {
      'passage_id': 'p0',
      'start': 2,
      'end': 6,
      'content_hash': doc['content_hash'],
    };
    await repo.highlight(doc['id'], 'café', locator);
    final highlight = (await store.all('highlights')).single;
    await repo.createNote(
      'Quote for article',
      documentId: doc['id'],
      highlightId: highlight['id'],
      sourceReference: {
        'title': doc['title'],
        'quoted_text': 'café',
        'locator_json': locator,
      },
    );
    await repo.highlight(doc['id'], 'café', locator);
    expect(
      (await store.all('highlights'))
          .where((h) => h['metadata_json']?['removed'] != true),
      isEmpty,
    );
    expect((await store.all('notes')).single['body'], 'Quote for article');
    expect(await repo.download(doc['id']), bytes);
    expect(
      (await store.search('café')).where((r) => r['entity'] == 'highlights'),
      isEmpty,
    );
    await repo.highlight(doc['id'], 'café', locator);
    expect(
      (await store.all('highlights'))
          .where((h) => h['metadata_json']?['removed'] != true)
          .length,
      1,
    );
    api.client.close();
  });

  test('one shared note updates in every attached document; duplicating replaces only the selected attachment', () async {
    var requests = 0;
    final api = WorkspaceApi(
      client: MockClient((_) async {
        requests++;
        throw StateError('No backend');
      }),
    );
    final repo = WorkspaceRepository(api, store);
    final source = await repo.importLocal(
      Uint8List.fromList(utf8.encode('Original source')),
      'source.txt',
    );
    final note = await repo.createNote(
      'Shared body',
      documentId: source['id'],
      sourceReference: {
        'quoted_text': 'Original',
        'locator_json': {'passage_id': 'p0', 'start': 0, 'end': 8},
      },
    );
    final first = await repo.createDraft(title: 'First');
    final second = await repo.createDraft(title: 'Second');
    await repo.appendSourceNote(first, note);
    await repo.appendSourceNote(second, note);
    await repo.updateNote(note, 'Changed everywhere');
    final all = await store.all('notes');
    for (final draft in all.where(
      (n) => n['metadata_json']?['kind'] == 'draft',
    )) {
      expect(
        attachedNote(draft['metadata_json']['references'].single, all)!['body'],
        'Changed everywhere',
      );
      expect(draft['body'], '');
    }
    await expectLater(repo.updateNote(note, 'Stale'), throwsStateError);
    final original = (await store.get('notes', note['id']))!;
    final destination = (await store.get('notes', first['id']))!;
    final copy = await repo.duplicateNote(
      original,
      draft: destination,
      referenceIndex: 0,
    );
    expect(copy['id'], isNot(original['id']));
    expect(
      copy['metadata_json']['note_key'],
      isNot(original['metadata_json']['note_key']),
    );
    expect(
      copy['metadata_json']['source_reference'],
      original['metadata_json']['source_reference'],
    );
    await repo.updateNote(copy, 'Only first document');
    final updated = await store.all('notes');
    final firstNow = (await store.get('notes', first['id']))!;
    final secondNow = (await store.get('notes', second['id']))!;
    expect(
      attachedNote(
        firstNow['metadata_json']['references'].single,
        updated,
      )!['body'],
      'Only first document',
    );
    expect(
      attachedNote(
        secondNow['metadata_json']['references'].single,
        updated,
      )!['body'],
      'Changed everywhere',
    );
    final count = updated.length;
    await expectLater(
      repo.duplicateNote(original, draft: destination, referenceIndex: 0),
      throwsStateError,
    );
    expect((await store.all('notes')).length, count);
    expect(requests, 0);
  });

  test('legacy snapshots acquire shared identity on edit without changing their saved body or provenance', () async {
    final repo = WorkspaceRepository(WorkspaceApi(), store);
    final doc = await repo.importLocal(
      Uint8List.fromList(utf8.encode('source')),
      'source.txt',
    );
    final ref = {
      'title': 'source.txt',
      'content_hash': doc['content_hash'],
      'quoted_text': 'source',
      'locator_json': {'passage_id': 'p0', 'start': 0, 'end': 6},
    };
    await store.put('notes', {
      'id': -2,
      'document_id': doc['id'],
      'body': 'Old note',
      'version': 1,
      'metadata_json': {'source_reference': ref},
    });
    const legacyBody = 'My introduction\n\nsource\nOld note\n— source.txt';
    await store.put('notes', {
      'id': -3,
      'body': legacyBody,
      'version': 1,
      'metadata_json': {
        'kind': 'draft',
        'references': [
          {...ref, 'note_body': 'Old note'},
        ],
      },
    });
    await repo.updateNote((await store.get('notes', -2))!, 'New note');
    final draft = (await store.get('notes', -3))!;
    expect(draft['body'], legacyBody);
    expect(draftAuthoredBody(draft), 'My introduction');
    expect(
      attachedNote(
        draft['metadata_json']['references'].single,
        await store.all('notes'),
      )!['body'],
      'New note',
    );
    expect(
      draft['metadata_json']['references'].single['quoted_text'],
      'source',
    );
  });

  test('ambiguous historical copies never drift to another note after one candidate changes', () async {
    final repo = WorkspaceRepository(WorkspaceApi(), store);
    final doc = await repo.importLocal(
      Uint8List.fromList(utf8.encode('source')),
      'source.txt',
    );
    final ref = {
      'title': 'source.txt',
      'quoted_text': 'source',
      'locator_json': {'passage_id': 'p0', 'start': 0, 'end': 6},
    };
    for (final id in [-2, -3]) {
      await store.put('notes', {
        'id': id,
        'document_id': doc['id'],
        'body': 'Same thought',
        'version': 1,
        'metadata_json': {'source_reference': ref},
      });
    }
    await store.put('notes', {
      'id': -4,
      'body': '',
      'version': 1,
      'metadata_json': {
        'kind': 'draft',
        'references': [
          {...ref, 'note_body': 'Same thought'},
        ],
      },
    });
    await repo.updateNote((await store.get('notes', -2))!, 'Changed first');
    final reference = (await store.get(
      'notes',
      -4,
    ))!['metadata_json']['references'].single;
    expect(reference['historical_only'], true);
    expect(attachedNote(reference, await store.all('notes')), isNull);
    await repo.updateNote((await store.get('notes', -3))!, 'Changed second');
    expect(
      (await store.get(
        'notes',
        -4,
      ))!['metadata_json']['references'].single['note_key'],
      isNull,
    );
    expect(reference['note_body'], 'Same thought');
  });

  test('drafts collect source notes and preserve immutable references after editing', () async {
    final api = WorkspaceApi(
      client: MockClient((_) async => throw StateError('No backend')),
    );
    final repo = WorkspaceRepository(api, store);
    final doc = await repo.importLocal(
      Uint8List.fromList(utf8.encode('😀 café source')),
      'source.txt',
    );
    final locator = {'passage_id': 'p0', 'start': 2, 'end': 6};
    final created = await repo.createNote(
      '**Use** *this*',
      documentId: doc['id'],
      sourceReference: {'quoted_text': 'café', 'locator_json': locator},
    );
    final sourceNote = (await store.all('notes')).single;
    expect(created['id'], sourceNote['id']);
    await expectLater(
      repo.createNote(
        'Wrong',
        documentId: doc['id'],
        sourceReference: {'quoted_text': 'wrong', 'locator_json': locator},
      ),
      throwsArgumentError,
    );
    final draft = await repo.createDraft(title: 'My research');
    expect((await store.get('notes', draft['id']))!['title'], 'My research');
    await expectLater(repo.createDraft(title: ''), throwsArgumentError);
    expect(draft['body'], '');
    await repo.appendSourceNote(draft, sourceNote);
    await expectLater(repo.updateNote(draft, 'Stale edit'), throwsStateError);
    final current = (await store.get('notes', draft['id']))!;
    expect(current['body'], '');
    expect(
      current['metadata_json']['references'].single['note_key'],
      sourceNote['metadata_json']['note_key'],
    );
    expect(
      current['metadata_json']['references'].single['note_body'],
      '**Use** *this*',
    );
    await repo.updateNote(current, 'Full article', title: 'My article');
    final edited = (await store.get('notes', draft['id']))!;
    expect(edited['metadata_json']['references'].single['quoted_text'], isNull);
    expect(
      sourceNote['metadata_json']['source_reference']['quoted_text'],
      'café',
    );
    expect(
      edited['metadata_json']['references'].single['locator_json']['start'],
      2,
    );
    expect(
      (await store.get('notes', sourceNote['id']))!['body'],
      '**Use** *this*',
    );
    await repo.createDraft();
    final another = (await store.all('notes')).firstWhere(
      (n) => n['metadata_json']?['kind'] == 'draft' && n['id'] != draft['id'],
    );
    await repo.appendSourceNote(another, sourceNote);
    expect(
      (await store.get(
        'notes',
        another['id'],
      ))!['metadata_json']['references'].length,
      1,
    );
    api.client.close();
  });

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
    await store.setActiveReader(doc['id']);
    await store.saveReaderPosition(doc['id'], {
      'passage_id': 'p0',
      'fraction': 0.3,
    });
    await repo.upgrade(1, access());
    expect((await store.activeReader())!['id'], 10);
    expect(await store.readerPosition(10), {
      'passage_id': 'p0',
      'fraction': 0.3,
    });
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
