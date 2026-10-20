import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:mobile/data/api.dart';
import 'package:mobile/data/migration.dart';
import 'package:mobile/data/mode.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/shared_notes.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/workspace_note_editor.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

class DeletingReaderRepository extends ReaderRepository {
  bool failDelete = false;
  DeletingReaderRepository(super.api, super.store);
  @override
  Future<void> deleteNote(Map<String, dynamic> note) async {
    if (failDelete) {
      failDelete = false;
      throw StateError('Delete unavailable');
    }
    (store as ReaderStore).notes.removeWhere((n) => n['id'] == note['id']);
  }
}

Map<String, dynamic> widgetNote(int id, String body, int start, int end) => {
  'id': id,
  'document_id': -1,
  'body': body,
  'version': 1,
  'metadata_json': {
    'source_reference': {
      'title': 'Source',
      'quoted_text': 'original',
      'locator_json': {'passage_id': 'p0', 'start': start, 'end': end},
    },
  },
};

void main() {
  late LocalStore store;
  late WorkspaceApi api;
  late WorkspaceRepository repo;
  var requests = 0;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    requests = 0;
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    api = WorkspaceApi(
      client: MockClient((_) async {
        requests++;
        throw StateError('No backend');
      }),
    );
    repo = WorkspaceRepository(api, store);
    await store.put('documents', {
      'id': -1,
      'title': 'Source',
      'type': 'text',
      'version': 1,
      'content_hash': 'hash',
      'passages': [
        {'id': 'p0', 'type': 'p', 'text': 'Exact original source'},
      ],
    });
  });
  tearDown(() async {
    api.client.close();
    await store.db.close();
  });
  Future<Map<String, dynamic>> note() => repo.createNote(
    'My thought',
    documentId: -1,
    sourceReference: {
      'quoted_text': 'original',
      'locator_json': {'passage_id': 'p0', 'start': 6, 'end': 14},
    },
  );

  test('local deletion hides note/search, preserves originals, highlights, snapshots and attachments', () async {
    final saved = await note();
    await repo.highlight(-1, 'original', {
      'passage_id': 'p0',
      'start': 6,
      'end': 14,
    });
    final draft = await repo.createDraft(title: 'My writing');
    await repo.appendSourceNote(draft, saved);
    final source = await store.get('documents', -1);
    final highlights = await store.all('highlights');
    await repo.deleteNote(saved);
    expect(await store.get('notes', saved['id']), isNull);
    expect((await store.all('notes')).map((n) => n['id']), [draft['id']]);
    expect(
      (await store.search('My thought')).where((r) => r['id'] == saved['id']),
      isEmpty,
    );
    expect(await store.get('documents', -1), source);
    expect(await store.all('highlights'), highlights);
    final remaining = (await store.get('notes', draft['id']))!;
    final ref = remaining['metadata_json']['references'][0];
    expect(ref['note_body'], 'My thought');
    expect(attachedNote(ref, await store.all('notes')), isNull);
    final snapshot = await WorkspaceMigrator(repo).snapshot();
    final row = (snapshot['rows'] as List).singleWhere(
      (r) => r['entity'] == 'notes' && r['id'] == saved['id'],
    );
    final deleted = jsonDecode(row['payload_json']);
    expect(deleted['deleted_at'], isNotNull);
    expect(
      deleted['metadata_json']['note_key'],
      saved['metadata_json']['note_key'],
    );
    expect(
      deleted['metadata_json']['source_reference'],
      saved['metadata_json']['source_reference'],
    );
    expect(deleted['body'], 'My thought');
    expect(deleted['version'], 2);
    expect(await store.meta('dirty'), 'true');
    expect(await store.pending(), isEmpty);
    await repo.sync();
    expect(requests, 0);
  });

  test('complete migration acknowledgement preserves deleted identities without restoring the note', () async {
    final saved = await note();
    await repo.deleteNote(saved);
    final key = await store.identity('notes', saved['id']);
    final uploaded = <Map<String, dynamic>>[];
    late String workspace;
    final transport = WorkspaceApi(
      client: MockClient((request) async {
        final body = request.body.isEmpty
            ? <String, dynamic>{}
            : jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/migrations')) {
          workspace = body['workspace_id'];
          return http.Response('{"received":[]}', 200);
        }
        if (request.url.path.endsWith('/records')) {
          uploaded.addAll(
            (body['records'] as List).map((r) => Map<String, dynamic>.from(r)),
          );
          return http.Response('{}', 200);
        }
        if (request.url.path.endsWith('/complete')) {
          final maps = <String, Map<String, int>>{};
          final records = <String, Map<String, dynamic>>{};
          for (final row in uploaded) {
            (maps[row['entity']] ??= {})[row['local_id']] =
                row['entity'] == 'documents' ? 10 : 20;
          }
          for (final row in uploaded) {
            final payload =
                jsonDecode(row['payload_json']) as Map<String, dynamic>;
            if (payload['document_id'] != null) {
              payload['document_id'] =
                  maps['documents']![payload['document_id']];
            }
            (records[row['entity']] ??= {})[row['local_id']] = {
              ...payload,
              'id': maps[row['entity']]![row['local_id']],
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
        throw StateError('Unexpected request');
      }),
    );
    addTearDown(transport.client.close);
    repo = WorkspaceRepository(transport, store);
    await repo.upgrade(1, {
      'active': true,
      'ends_at': DateTime.now()
          .add(const Duration(days: 1))
          .toUtc()
          .toIso8601String(),
    });
    expect(repo.mode, WorkspaceMode.synced);
    expect(await store.all('notes'), isEmpty);
    expect(await store.get('notes', 20), isNull);
    expect(await store.identity('notes', 20), key);
    expect(
      (await store.get('documents', 10))!['passages'][0]['text'],
      'Exact original source',
    );
    final rows = await store.db.query(
      'records',
      where: 'entity=?',
      whereArgs: ['notes'],
    );
    expect(
      jsonDecode(rows.single['payload'] as String)['deleted_at'],
      isNotNull,
    );
    expect(await store.meta('migration_snapshot'), isNull);
  });

  test(
    'stale deletion, migrating mode and write failure retain the note',
    () async {
      final saved = await note();
      await repo.updateNote(saved, 'Latest thought');
      await expectLater(repo.deleteNote(saved), throwsStateError);
      var fresh = (await store.get('notes', saved['id']))!;
      expect(fresh['body'], 'Latest thought');
      repo.mode = WorkspaceMode.migrating;
      repo.entitlement = CloudEntitlement(
        verifiedActive: true,
        endsAt: DateTime.now().add(const Duration(days: 1)),
      );
      await expectLater(repo.deleteNote(fresh), throwsStateError);
      repo.mode = WorkspaceMode.local;
      await store.db.execute(
        "CREATE TRIGGER reject_delete BEFORE INSERT ON records WHEN NEW.entity = 'notes' AND json_extract(NEW.payload, '\$.deleted_at') IS NOT NULL BEGIN SELECT RAISE(ABORT, 'disk failure'); END",
      );
      await expectLater(
        repo.deleteNote(fresh),
        throwsA(isA<DatabaseException>()),
      );
      expect(await store.get('notes', saved['id']), fresh);
      expect(await store.search('Latest thought'), isNotEmpty);
    },
  );

  for (final pages in [false, true]) {
    testWidgets(
      'reader deletion can be cancelled, clears symbols/editor and preserves other notes, pages=$pages',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final store = ReaderStore({
          'id': -1,
          'title': 'Source',
          'type': 'text',
          'passages': [
            {'id': 'p0', 'type': 'p', 'text': 'Exact original source'},
          ],
        });
        final repo = DeletingReaderRepository(api, store);
        final other = widgetNote(-11, 'Another thought', 15, 21);
        store.notes.addAll([widgetNote(-10, 'My thought', 6, 14), other]);
        await store.setMeta('reader_mode', pages ? 'pages' : 'scroll');
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(
              document: (await store.get('documents', -1))!,
              repo: repo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byType(FloatingActionButton));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Text note'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('My thought'),
          ),
        );
        await tester.pumpAndSettle();
        final beforeDeleteEditor = tester
            .widget<q.QuillEditor>(find.byType(q.QuillEditor))
            .controller;
        beforeDeleteEditor.replaceText(
          0,
          beforeDeleteEditor.document.length - 1,
          'Unfinished thought',
          const TextSelection.collapsed(offset: 18),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Delete note').last);
        await tester.pumpAndSettle();
        expect(find.textContaining('historical copy'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('Update note'), findsOneWidget);
        expect((await store.all('notes')).length, 2);
        expect(
          beforeDeleteEditor.document.toPlainText(),
          'Unfinished thought\n',
        );
        repo.failDelete = true;
        await tester.tap(find.byTooltip('Delete note').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete note'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Delete unavailable'), findsOneWidget);
        expect((await store.all('notes')).length, 2);
        expect(
          beforeDeleteEditor.document.toPlainText(),
          'Unfinished thought\n',
        );

        await tester.tap(find.byTooltip('Delete note').last);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete note'));
        await tester.pumpAndSettle();
        expect(find.text('My thought'), findsNothing);
        expect(find.text('Save note'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Another thought'),
          ),
          findsOneWidget,
        );
        expect((await store.all('notes')).single['id'], other['id']);
        final editor = tester
            .widget<q.QuillEditor>(find.byType(q.QuillEditor))
            .controller;
        expect(editor.document.toPlainText(), '\n');
        await tester.tap(find.byTooltip('Close editor'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Open note'), findsOneWidget);
        expect(requests, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }

  testWidgets(
    'note editor deletes with confirmation and returns to its parent',
    (tester) async {
      final store = ReaderStore({'id': -1, 'title': 'Source', 'passages': []});
      final saved = widgetNote(-10, 'My thought', 6, 14);
      store.notes.add(saved);
      final repo = DeletingReaderRepository(api, store);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open editor'),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        WorkspaceNoteEditor(repo: repo, note: saved),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete note'));
      await tester.pumpAndSettle();
      expect(find.text('Open editor'), findsOneWidget);
      expect(await store.all('notes'), isEmpty);
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
