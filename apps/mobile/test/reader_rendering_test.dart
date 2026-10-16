import 'dart:typed_data';

import 'package:mobile/widgets/source_notebook_entry.dart';
import 'package:mobile/widgets/workspace_note_editor.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter/material.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/main.dart';

class ReaderStore implements LocalStore {
  final Map<String, dynamic> document;
  final notes = <Map<String, dynamic>>[];
  final Map<String, dynamic>? progress;
  Map<String, dynamic>? savedPosition;
  int positionWrites = 0;
  ReaderStore(this.document, {this.progress});
  @override
  Future<Uint8List?> cachedFile(int documentId) async => null;
  @override
  Future<Map<String, dynamic>?> readerPosition(int documentId) async =>
      savedPosition;
  @override
  Future<void> saveReaderPosition(
    int documentId,
    Map<String, dynamic> position,
  ) async {
    savedPosition = Map.from(position);
    positionWrites++;
  }

  @override
  Future<Map<String, dynamic>?> get(String entity, int id) async =>
      entity == 'reading_progress'
      ? progress
      : entity == 'documents'
      ? document
      : entity == 'notes'
      ? notes.where((n) => n['id'] == id).firstOrNull
      : null;
  @override
  Future<List<Map<String, dynamic>>> all(String entity) async =>
      entity == 'notes' ? notes.toList() : [];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class ReaderRepository extends WorkspaceRepository {
  ReaderRepository(super.api, ReaderStore super.store);
  @override
  Future<Map<String, dynamic>> createNote(
    String body, {
    int? documentId,
    int? highlightId,
    Map<String, dynamic>? sourceReference,
  }) async {
    final note = <String, dynamic>{
      'id': -10,
      'body': body,
      'document_id': documentId,
      'version': 1,
      'metadata_json': {'source_reference': sourceReference},
    };
    (store as ReaderStore).notes.add(note);
    return note;
  }

  int draftCreates = 0;
  bool failCopy = false;
  @override
  Future<Map<String, dynamic>> createDraft({
    String title = 'Untitled document',
  }) async {
    draftCreates++;
    final draft = <String, dynamic>{
      'id': -100 - draftCreates,
      'title': title,
      'body': '',
      'version': 1,
      'metadata_json': {'kind': 'draft'},
    };
    (store as ReaderStore).notes.add(draft);
    return draft;
  }

  @override
  Future<void> appendSourceNote(
    Map<String, dynamic> draft,
    Map<String, dynamic> note,
  ) async {
    if (failCopy) {
      failCopy = false;
      throw StateError('Retry copy');
    }
    draft['body'] = note['body'];
  }

  @override
  Future<void> updateNote(
    Map<String, dynamic> note,
    String body, {
    String? title,
  }) async {
    final records = (store as ReaderStore).notes;
    final index = records.indexWhere((n) => n['id'] == note['id']);
    records[index] = {...note, 'body': body, 'version': note['version'] + 1};
  }
}

void main() {
  testWidgets(
    'PDF reader hides PDFium division marker in the reported phrase without rewriting text',
    (tester) async {
      const raw =
          "has helped convince the world that Etiopi\u0002ans' natural state was starvation";
      final document = <String, dynamic>{
        'id': -1,
        'title': 'PDF prose',
        'type': 'pdf',
        'extraction_status': 'ready',
        'passages': [
          {'id': 'page1', 'type': 'p', 'page': 1, 'text': raw},
        ],
      };
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No backend');
        }),
      );
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: document,
            repo: ReaderRepository(api, ReaderStore(document)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final passage = tester.widget<SelectableText>(
        find.byType(SelectableText),
      );
      expect(
        passage.data,
        "has helped convince the world that Etiopians' natural state was starvation",
      );
      expect(document['passages'][0]['text'], raw);
      expect(requests, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );
  testWidgets(
    'document shows only note content until See reference opens the original anchor',
    (tester) async {
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      final store = ReaderStore({
        'id': -1,
        'title': 'Source',
        'passages': [
          {'id': 'p7', 'text': 'Original quotation'},
        ],
      });
      store.notes.add({
        'id': -10,
        'document_id': -1,
        'body': 'Only my thought',
        'version': 1,
        'metadata_json': {
          'note_key': 'shared',
          'source_reference': {
            'title': 'Source',
            'quoted_text': 'Original quotation',
            'locator_json': {'passage_id': 'p7', 'start': 0, 'end': 18},
          },
        },
      });
      final draft = <String, dynamic>{
        'id': -20,
        'title': 'Writing',
        'body': '',
        'version': 1,
        'metadata_json': {
          'kind': 'draft',
          'references': [
            {
              'note_key': 'shared',
              'note_body': 'Only my thought',
              'title': 'Source',
            },
          ],
        },
      };
      store.notes.add(draft);
      Map<String, dynamic>? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceNoteEditor(
            repo: ReaderRepository(api, store),
            note: draft,
            onOpenSource: (doc) async {
              opened = doc;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Only my thought'), findsOneWidget);
      expect(find.text('Original quotation'), findsNothing);
      expect(opened, isNull);
      await tester.tap(find.text('See reference'));
      await tester.pumpAndSettle();
      expect(find.text('Original quotation'), findsOneWidget);
      await tester.tap(find.text('Go to passage'));
      await tester.pumpAndSettle();
      expect(find.text('Original quotation'), findsNothing);
      expect(opened!['id'], -1);
      expect(opened!['open_passage_id'], 'p7');
      expect(draft['body'], '');
      expect(
        store.notes.first['metadata_json']['source_reference']['quoted_text'],
        'Original quotation',
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'notebook note editing is content only and refreshes the shared attachment',
    (tester) async {
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      final store = ReaderStore({'id': -1});
      final source = <String, dynamic>{
        'id': -10,
        'document_id': -1,
        'body': 'Shared text',
        'version': 1,
        'metadata_json': {'note_key': 'shared'},
      };
      final draft = <String, dynamic>{
        'id': -20,
        'title': 'Parent document',
        'body': '',
        'version': 1,
        'metadata_json': {
          'kind': 'draft',
          'references': [
            {'note_key': 'shared', 'note_body': 'Snapshot', 'title': 'Source'},
          ],
        },
      };
      store.notes.addAll([source, draft]);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceNoteEditor(
            repo: ReaderRepository(api, store),
            note: draft,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Shared text'), findsOneWidget);
      await tester.tap(find.text('Edit note'));
      await tester.pumpAndSettle();
      expect(find.text('Edit document'), findsNothing);
      expect(find.text('Document title'), findsNothing);
      expect(
        find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Note text',
        ),
        findsOneWidget,
      );
      final rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.replaceText(
        0,
        rich.document.length - 1,
        'Globally edited',
        const TextSelection.collapsed(offset: 15),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Globally edited'), findsOneWidget);
      expect(
        store.notes.firstWhere((n) => n['id'] == -10)['body'],
        'Globally edited',
      );
      expect(draft['title'], 'Parent document');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'automatically saves within a long passage, restores it and flushes on background and exit',
    (tester) async {
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No backend');
        }),
      );
      addTearDown(api.client.close);
      final document = <String, dynamic>{
        'id': -1,
        'title': 'Automatic resume',
        'type': 'text',
        'extraction_status': 'ready',
        'passages': List.generate(
          30,
          (i) => {
            'id': 'p$i',
            'type': 'p',
            'text': 'Passage $i long readable text. ' * 100,
          },
        ),
      };
      final store = ReaderStore(document);
      Widget reader(int session) => MaterialApp(
        home: SourceReader(
          key: ValueKey(session),
          document: document,
          repo: WorkspaceRepository(api, store),
        ),
      );
      await tester.pumpWidget(reader(1));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -650),
      );
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 650));
      final saved = Map<String, dynamic>.from(store.savedPosition!);
      expect(saved['passage_id'], 'p0');
      expect(saved['fraction'], greaterThan(0));
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      final writesBeforeRestore = store.positionWrites;
      await tester.pumpWidget(reader(2));
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byType(ScrollablePositionedList));
      final item = tester.getRect(find.byKey(const ValueKey('p0')));
      final fraction = (viewport.top - item.top) / item.height;
      expect(fraction, closeTo(saved['fraction'], 0.005));
      // Initial layout must never overwrite a checkpoint with the document start.
      expect(store.positionWrites, writesBeforeRestore);
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(store.savedPosition!['fraction'], greaterThan(saved['fraction']));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final background = store.savedPosition!['fraction'];
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(store.savedPosition!['fraction'], greaterThan(background));
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'explicit note target wins over automatic checkpoint; stale checkpoints fall back to bookmark',
    (tester) async {
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      final document = <String, dynamic>{
        'id': -1,
        'title': 'Resume priority',
        'type': 'text',
        'open_passage_id': 'p15',
        'extraction_status': 'ready',
        'passages': List.generate(
          20,
          (i) => {'id': 'p$i', 'type': 'p', 'text': 'Passage $i ' * 20},
        ),
      };
      final store = ReaderStore(
        document,
        progress: {
          'position_data_json': {'passage_id': 'p10'},
        },
      )..savedPosition = {'passage_id': 'p7', 'fraction': 0.4};
      Widget reader(int session) => MaterialApp(
        home: SourceReader(
          key: ValueKey(session),
          document: document,
          repo: WorkspaceRepository(api, store),
        ),
      );
      await tester.pumpWidget(reader(1));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 15);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      document.remove('open_passage_id');
      store.savedPosition = {'passage_id': 'deleted', 'fraction': 0.5};
      await tester.pumpWidget(reader(2));
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 10);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    },
  );

  testWidgets(
    'reflowed selections retain exact source quotation and offsets in new notes',
    (tester) async {
      const raw = '😀 inter\u00adna-\r\ntional\ntext';
      final document = <String, dynamic>{
        'id': -1,
        'title': 'Wrapped source',
        'type': 'text',
        'extraction_status': 'ready',
        'passages': [
          {'id': 'p0', 'type': 'p', 'text': raw},
        ],
      };
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No backend');
        }),
      );
      addTearDown(api.client.close);
      final store = ReaderStore(document);
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: document,
            repo: ReaderRepository(api, store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final passage = tester.widget<SelectableText>(
        find.byType(SelectableText),
      );
      expect(passage.data, '😀 international text');
      passage.onSelectionChanged!(
        const TextSelection(baseOffset: 3, extentOffset: 16),
        SelectionChangedCause.longPress,
      );
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      final rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.replaceText(
        0,
        0,
        'My thought',
        const TextSelection.collapsed(offset: 10),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save note'));
      await tester.pumpAndSettle();
      final reference = store.notes.single['metadata_json']['source_reference'];
      expect(reference['quoted_text'], 'inter\u00adna-\r\ntional');
      expect(reference['locator_json']['start'], 2);
      expect(reference['locator_json']['end'], 19);
      expect(document['passages'][0]['text'], raw);
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'long reader builds a bounded window and jumps to unbuilt note checkpoints locally',
    (tester) async {
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No backend');
        }),
      );
      addTearDown(api.client.close);
      final document = <String, dynamic>{
        'id': -1,
        'title': 'Long source',
        'type': 'text',
        'extraction_status': 'ready',
        'passages': List.generate(
          1500,
          (i) => {
            'id': 'p$i',
            'type': i % 9 == 0 ? 'h2' : 'p',
            'text':
                'Passage $i 😀 café ${'Variable height text. ' * (i % 5 + 1)}',
          },
        ),
      };
      final store = ReaderStore(document);
      store.notes.add({
        'id': -2,
        'document_id': -1,
        'body': 'Last passage note',
        'metadata_json': {
          'source_reference': {
            'locator_json': {'passage_id': 'p1499', 'start': 0, 'end': 7},
          },
        },
      });
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: document,
            repo: WorkspaceRepository(api, store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SelectableText).evaluate().length, lessThan(30));
      expect(find.byKey(const ValueKey('p1499')), findsNothing);
      final list = tester.widget<ScrollablePositionedList>(
        find.byType(ScrollablePositionedList),
      );
      await tester.drag(
        find.byType(ScrollablePositionedList),
        const Offset(0, -700),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Slider>(find.byType(Slider)).value, greaterThan(0));
      // Position updates must not rebuild the reading body.
      expect(
        identical(list, tester.widget(find.byType(ScrollablePositionedList))),
        isTrue,
      );
      await tester.tap(find.text('● 1500'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('p1499')), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 1499);
      expect(find.byType(SelectableText).evaluate().length, lessThan(30));
      expect(find.byTooltip('Notes here (1) or add note'), findsOneWidget);
      // The slider can also return directly to an item that has been disposed.
      tester.widget<Slider>(find.byType(Slider)).onChanged!(0);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('p0')), findsOneWidget);
      expect(tester.widget<Slider>(find.byType(Slider)).value, 0);
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );
  for (final explicitTarget in [false, true]) {
    testWidgets(
      'long reader restores distant ${explicitTarget ? 'explicit note target before bookmark' : 'bookmark'}',
      (tester) async {
        final api = WorkspaceApi(
          client: MockClient((_) async => throw StateError('No backend')),
        );
        addTearDown(api.client.close);
        final document = <String, dynamic>{
          'id': -1,
          'title': 'Resume source',
          'type': 'text',
          'extraction_status': 'ready',
          if (explicitTarget) 'open_passage_id': 'p900',
          'passages': List.generate(
            1000,
            (i) => {'id': 'p$i', 'type': 'p', 'text': 'Passage $i ' * 15},
          ),
        };
        final store = ReaderStore(
          document,
          progress: {
            'position_data_json': {'passage_id': 'p700'},
          },
        );
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(
              document: document,
              repo: WorkspaceRepository(api, store),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final target = explicitTarget ? 900 : 700;
        expect(find.byKey(ValueKey('p$target')), findsOneWidget);
        expect(tester.widget<Slider>(find.byType(Slider)).value, target);
        expect(find.byType(SelectableText).evaluate().length, lessThan(30));
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'source notebook contains only the note and opens its passage on tap',
    (tester) async {
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SourceNotebookEntry(
              note: {
                'body': 'My thought',
                'metadata_json': {
                  'source_reference': {
                    'quoted_text': 'Source text must not appear',
                    'locator_json': {'passage_id': 'p7'},
                  },
                },
              },
              onOpen: () => opened = true,
              onEdit: () {},
              onAdd: () {},
            ),
          ),
        ),
      );
      expect(find.text('My thought'), findsOneWidget);
      expect(find.text('Source text must not appear'), findsNothing);
      await tester.tap(find.text('My thought'));
      expect(opened, true);
    },
  );
  testWidgets(
    'create-and-add retains its new document when append fails and retries without duplicates',
    (tester) async {
      final store = ReaderStore({'id': -1});
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      final repo = ReaderRepository(api, store)..failCopy = true;
      final note = <String, dynamic>{
        'id': -10,
        'document_id': -1,
        'body': '**My thought**',
        'version': 1,
      };
      store.notes.add(note);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => TextButton(
                onPressed: () => chooseDraft(ctx, repo, note),
                child: const Text('Choose document'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose document'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'New article');
      await tester.tap(find.text('Create document and add note'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Retry copy'), findsOneWidget);
      expect(repo.draftCreates, 1);
      await tester.tap(find.text('New article'));
      await tester.pumpAndSettle();
      expect(repo.draftCreates, 1);
      expect(
        store.notes
            .where((n) => n['metadata_json']?['kind'] == 'draft')
            .single['body'],
        '**My thought**',
      );
      expect(note['document_id'], -1);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'floating editor saves and edits local source notes and retains checkpoint without transport',
    (tester) async {
      final doc = <String, dynamic>{
        'id': -1,
        'title': 'source.txt',
        'type': 'text',
        'extraction_status': 'ready',
        'passages': [
          {'id': 'p0', 'type': 'p', 'text': '😀 café source'},
        ],
      };
      final store = ReaderStore(doc);
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No backend');
        }),
      );
      addTearDown(api.client.close);
      final repo = ReaderRepository(api, store);
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(document: doc, repo: repo),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      var rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.replaceText(
        0,
        rich.document.length - 1,
        'A local thought',
        const TextSelection.collapsed(offset: 15),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close editor'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      expect(rich.document.toPlainText(), 'A local thought\n');
      await tester.scrollUntilVisible(
        find.text('Save note'),
        180,
        scrollable: find
            .descendant(
              of: find.byType(Drawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Save note'));
      await tester.pumpAndSettle();
      final created = (await store.all('notes')).single;
      expect(created['document_id'], doc['id']);
      expect(
        created['metadata_json']['source_reference']['quoted_text'],
        '😀 café source',
      );
      expect(
        created['metadata_json']['source_reference']['locator_json']['end'],
        13,
      );
      rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.replaceText(
        0,
        rich.document.length - 1,
        'An edited thought',
        const TextSelection.collapsed(offset: 17),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Save note'),
        180,
        scrollable: find
            .descendant(
              of: find.byType(Drawer),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Save note'));
      await tester.pumpAndSettle();
      expect((await store.all('notes')).single['body'], 'An edited thought');
      expect((await store.all('notes')).single['version'], 2);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('● 1'), findsOneWidget);
      await tester.tap(find.text('● 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Edit note: An edited thought'), findsOneWidget);
      rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      expect(rich.document.toPlainText(), '\n');

      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'reader scales heading levels without changing source text or calling backend',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('Local reading must not call the backend');
        }),
      );
      addTearDown(api.client.close);
      final document = <String, dynamic>{
        'id': -1,
        'title': 'A readable document title',
        'type': 'text',
        'extraction_status': 'ready',
        'publisher': 'Reading Workspace',
        'author': 'An author',
        'passages': [
          {'id': 'p0', 'type': 'h1', 'text': 'Heading'},
          {'id': 'p1', 'type': 'h2', 'text': 'Subtitle'},
          {'id': 'p2', 'type': 'p', 'text': '😀 café source'},
        ],
      };
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: document,
            repo: WorkspaceRepository(api, ReaderStore(document)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      SelectableText passage(String text) => tester.widget<SelectableText>(
        find.byWidgetPredicate((w) => w is SelectableText && w.data == text),
      );
      expect(
        passage('Heading').style!.fontSize!,
        greaterThan(passage('Subtitle').style!.fontSize!),
      );
      expect(
        passage('Subtitle').style!.fontSize!,
        greaterThan(passage('😀 café source').style!.fontSize!),
      );
      expect(find.text('Reading Workspace · An author'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(PopupMenuButton<double>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Text size 27'));
      await tester.pumpAndSettle();
      expect(passage('Heading').style!.fontSize, closeTo(27 * 1.65, 0.001));
      expect(passage('😀 café source').data, '😀 café source');
      expect(requests, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
