import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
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

  test(
    'deleting a writing document keeps canonical source notes and other drafts',
    () async {
      final sourceNote = await note();
      final draft = await repo.createDraft(title: 'Remove this draft');
      final other = await repo.createDraft(title: 'Keep this draft');
      await repo.deleteNote(draft);
      expect(await store.get('notes', draft['id']), isNull);
      expect(await store.get('notes', sourceNote['id']), isNotNull);
      expect(await store.get('notes', other['id']), isNotNull);
      final snapshot = await WorkspaceMigrator(repo).snapshot();
      expect(
        (snapshot['rows'] as List).where((r) => r['id'] == draft['id']),
        hasLength(1),
      );
      expect(requests, 0);
    },
  );

  test('source deletion atomically removes file, notebook, highlights, position and search', () async {
    final sourceNote = await note();
    final draft = await repo.createDraft(title: 'Independent writing');
    await repo.appendSourceNote(draft, sourceNote);
    final doc = (await store.get('documents', -1))!;
    await store.file(-1, Uint8List.fromList([1, 2, 3]));
    await store.setActiveReader(-1);
    await store.saveReaderPosition(-1, {'passage_id': 'p0', 'fraction': 0});
    await store.put('highlights', {
      'id': -9,
      'document_id': -1,
      'version': 1,
      'selected_text': 'original',
      'metadata_json': {},
    });
    await store.put('notes', {...sourceNote, 'highlight_id': -9});
    await repo.deleteDocument(doc);
    expect(await store.get('documents', -1), isNull);
    expect(await store.cachedFile(-1), isNull);
    expect(await store.get('notes', sourceNote['id']), isNull);
    expect(await store.get('notes', draft['id']), isNotNull);
    expect(await store.search('original'), isEmpty);
    expect(await store.meta('active_reader'), isNull);
    final rows = (await WorkspaceMigrator(repo).snapshot())['rows'] as List;
    final deleted = jsonDecode(
      rows.singleWhere((r) => r['entity'] == 'documents')['payload_json'],
    );
    expect(deleted['deleted_at'], isNotNull);
    expect(deleted['has_file'], false);
    expect(
      rows
          .singleWhere((r) => r['entity'] == 'documents')
          .containsKey('file_hash'),
      false,
    );
    expect(requests, 0);
  });

  test('source deletion rejects stale versions, migration edits and rolls back on disk failure', () async {
    final sourceNote = await note();
    final doc = (await store.get('documents', -1))!;
    await store.file(-1, Uint8List.fromList([1]));
    await expectLater(
      repo.deleteDocument({...doc, 'version': 0}),
      throwsStateError,
    );
    repo.mode = WorkspaceMode.migrating;
    repo.entitlement = CloudEntitlement.fromJson({
      'active': true,
      'ends_at': DateTime.now().add(const Duration(days: 1)).toIso8601String(),
    });
    await expectLater(repo.deleteDocument(doc), throwsStateError);
    repo.mode = WorkspaceMode.local;
    await store.db.execute(
      "CREATE TRIGGER reject_source_delete BEFORE INSERT ON records WHEN NEW.entity = 'documents' AND json_extract(NEW.payload, '\$.deleted_at') IS NOT NULL BEGIN SELECT RAISE(ABORT, 'disk failure'); END",
    );
    await expectLater(
      repo.deleteDocument(doc),
      throwsA(isA<DatabaseException>()),
    );
    expect(await store.get('notes', sourceNote['id']), isNotNull);
    expect(await store.get('documents', -1), isNotNull);
    expect(await store.cachedFile(-1), isNotNull);
    expect(requests, 0);
  });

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
