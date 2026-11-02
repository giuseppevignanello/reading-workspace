import 'dart:typed_data';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/document_export.dart';
import 'package:mobile/data/local_backup.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/mode.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/shared_notes.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/widgets/external_source.dart';
import 'package:mobile/widgets/workspace_note_editor.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late LocalStore store;
  late WorkspaceRepository repo;
  var calls = 0;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    calls = 0;
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    final forbidden = MockClient((_) async {
      calls++;
      throw StateError('No transport');
    });
    repo = WorkspaceRepository(
      WorkspaceApi(client: forbidden),
      store,
      content: LocalContent(sourceClient: forbidden),
    );
  });
  tearDown(() async {
    await store.db.close();
    repo.api.client.close();
  });

  test('external source, shared multi-source writing, export and backup preserve provenance and originals offline', () async {
    final source = await repo.createExternalSource(
      '  Paper book 😀  ',
      author: 'Author',
      citation: 'Edition 2026',
    );
    expect(source['title'], 'Paper book 😀');
    expect(source['has_file'], false);
    expect(source['passages'], isNull);
    expect(source['content_hash'], isNull);
    expect(await store.cachedFile(source['id']), isNull);
    final uuid = await store.identity('documents', source['id']);
    final paperNote = await repo.createNote(
      'An idea from paper',
      documentId: source['id'],
      externalLocation: 'pp. 24–26',
    );
    final ref = paperNote['metadata_json']['source_reference'];
    expect(ref['source_uuid'], uuid);
    expect(ref['locator_json'], isNull);
    expect(ref['quoted_text'], isNull);
    final original = Uint8List.fromList(utf8.encode('Original text 😀'));
    final uploaded = await repo.importLocal(original, 'original.txt');
    final secondNote = await repo.createNote(
      'Another idea',
      documentId: uploaded['id'],
      sourceReference: {
        'quoted_text': uploaded['passages'][0]['text'],
        'locator_json': {
          'passage_id': uploaded['passages'][0]['id'],
          'start': 0,
          'end': (uploaded['passages'][0]['text'] as String).runes.length,
        },
      },
    );
    final draft = await repo.createDraft(title: 'Across sources');
    await repo.appendSourceNote(draft, paperNote);
    var current = (await store.get('notes', draft['id']))!;
    await repo.appendSourceNote(current, secondNote);
    await repo.updateNote(
      paperNote,
      'Revised idea',
      externalLocation: 'Chapter 3',
    );
    current = (await store.get('notes', draft['id']))!;
    final allNotes = await store.all('notes');
    expect(
      attachedNote(
        current['metadata_json']['references'][0],
        allNotes,
      )!['body'],
      'Revised idea',
    );
    final exported = DocumentExport.build(
      document: current,
      documents: await store.all('documents'),
      notes: allNotes,
      highlights: [],
      references: true,
    ).text();
    for (final text in [
      'Revised idea',
      'Another idea',
      'Paper book 😀',
      'Author',
      'Edition 2026',
      'Chapter 3',
    ]) {
      expect(exported, contains(text));
    }
    expect(exported, isNot(contains('Position unavailable')));
    final directory = await Directory.systemTemp.createTemp('external-backup-');
    final restored = await LocalStore.open(
      9,
      databasePath: '${directory.path}/restored.db',
    );
    try {
      await LocalBackup.decode(await LocalBackup.export(store))
          .restore(restored);
      expect(await restored.identity('documents', source['id']), uuid);
      expect(
        (await restored.get(
          'notes',
          paperNote['id'],
        ))!['metadata_json']['source_reference']['location'],
        'Chapter 3',
      );
      expect(await restored.cachedFile(uploaded['id']), original);
      expect(await restored.cachedFile(source['id']), isNull);
    } finally {
      await restored.db.close();
      await directory.delete(recursive: true);
    }
    await repo.deleteDocument(source);
    expect(await store.get('notes', paperNote['id']), isNull);
    expect(await store.get('notes', secondNote['id']), isNotNull);
    expect(await store.cachedFile(uploaded['id']), original);
    final historical = DocumentExport.build(
      document: (await store.get('notes', draft['id']))!,
      documents: await store.all('documents'),
      notes: await store.all('notes'),
      highlights: [],
      references: true,
    ).text();
    expect(historical, contains('An idea from paper'));
    expect(historical, contains('pp. 24–26'));
    await repo.sync();
    expect(calls, 0);
  });

  test('validation, missing sources, version conflicts and migration editing guard retain data', () async {
    await expectLater(repo.createExternalSource('  '), throwsArgumentError);
    await expectLater(
      repo.createExternalSource('😀' * 256),
      throwsArgumentError,
    );
    final source = await repo.createExternalSource('Paper');
    await expectLater(
      repo.createNote(' ', documentId: source['id']),
      throwsArgumentError,
    );
    await expectLater(
      repo.createNote(
        'Idea',
        documentId: source['id'],
        externalLocation: 'x' * 256,
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.createNote(
        'Idea',
        documentId: source['id'],
        sourceReference: {
          'locator_json': {'passage_id': 'fake', 'start': 0, 'end': 1},
        },
      ),
      throwsArgumentError,
    );
    await expectLater(
      repo.createNote('Idea', documentId: -123),
      throwsStateError,
    );
    final note = await repo.createNote('Idea', documentId: source['id']);
    await repo.updateNote(note, 'New idea');
    await expectLater(repo.updateNote(note, 'Stale idea'), throwsStateError);
    repo.mode = WorkspaceMode.migrating;
    repo.entitlement = CloudEntitlement(
      verifiedActive: true,
      endsAt: DateTime.now().toUtc().add(const Duration(days: 1)),
    );
    await expectLater(repo.createExternalSource('Blocked'), throwsStateError);
    expect((await store.all('documents')).length, 1);
    expect((await store.all('notes')).single['body'], 'New idea');
    expect(calls, 0);
  });

  Future<void> settleIO(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pumpAndSettle();
  }

  Widget app(Widget home, {ThemeMode mode = ThemeMode.light}) => MaterialApp(
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('it')],
    theme: ThemeData.light(useMaterial3: true),
    darkTheme: ThemeData.dark(useMaterial3: true),
    themeMode: mode,
    home: home,
  );

  testWidgets(
    'create a paper source in Italian, open notebook, save a located note and attach it to a writing document',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      Map<String, dynamic>? source;
      final draft = (await tester.runAsync(
        () => repo.createDraft(title: 'My essay'),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('it'),
          supportedLocales: const [Locale('it')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  source = await showDialog<Map<String, dynamic>>(
                    context: context,
                    builder: (_) => ExternalSourceDialog(repo: repo),
                  );
                },
                child: const Text('Add'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.text('Aggiungi una fonte senza file'), findsOneWidget);
      await tester.enterText(find.byType(TextField).at(0), 'Paper book');
      await tester.enterText(find.byType(TextField).at(1), 'Writer');
      await tester.tap(find.text('Crea quaderno'));
      await settleIO(tester);
      expect(source, isNotNull);
      var attempts = 0;
      await tester.pumpWidget(
        app(
          ExternalSourceNotebook(
            repo: repo,
            source: source!,
            onAddToDocument: (note) async {
              if (++attempts == 1) throw StateError('Append failed');
              await repo.appendSourceNote(draft, note);
            },
          ),
        ),
      );
      await settleIO(tester);
      await tester.tap(find.text('New note'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save note'),
            )
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'p. 42');
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.controller.replaceText(
        0,
        0,
        'A connected idea',
        const TextSelection.collapsed(offset: 16),
      );
      await tester.pump();
      await tester.tap(find.text('Save and add to document'));
      await settleIO(tester);
      expect(find.text('Append failed'), findsOneWidget);
      final afterFailure = (await tester.runAsync(() => store.all('notes')))!;
      expect(
        afterFailure.where((n) => n['document_id'] == source!['id']).length,
        1,
      );
      await tester.tap(find.text('Save and add to document'));
      await settleIO(tester);
      expect(find.text('p. 42'), findsOneWidget);
      final notes = (await tester.runAsync(() => store.all('notes')))!;
      expect(notes.where((n) => n['document_id'] == source!['id']).length, 1);
      final savedDraft = (await tester.runAsync(
        () => store.get('notes', draft['id']),
      ))!;
      expect(savedDraft['metadata_json']['references'].length, 1);
      expect(calls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'saved editor protects unsaved text on back; page edits preserve note identity',
    (tester) async {
      final source = (await tester.runAsync(
        () => repo.createExternalSource('Paper'),
      ))!;
      final note = (await tester.runAsync(
        () => repo.createNote(
          'Saved',
          documentId: source['id'],
          externalLocation: 'p. 1',
        ),
      ))!;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WorkspaceNoteEditor(repo: repo, note: note),
                  ),
                ),
                child: const Text('Edit'),
              ),
            ),
          ),
          mode: ThemeMode.dark,
        ),
      );
      await tester.tap(find.text('Edit'));
      await settleIO(tester);
      await tester.enterText(find.byType(TextField), 'p. 2');
      await tester.pump();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved note changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('p. 2'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await settleIO(tester);
      final updated = (await tester.runAsync(
        () => store.get('notes', note['id']),
      ))!;
      expect(updated['metadata_json']['source_reference']['location'], 'p. 2');
      expect(
        updated['metadata_json']['note_key'],
        note['metadata_json']['note_key'],
      );
      expect(updated['body'], 'Saved');
      expect(calls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'new notes fit narrow screens with enlarged text and keyboard; back preserves or discards explicitly',
    (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final source = (await tester.runAsync(
        () => repo.createExternalSource('A paper book'),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.6),
              viewInsets: const EdgeInsets.only(bottom: 240),
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ExternalNoteComposer(
                      repo: repo,
                      source: source,
                      onAddToDocument: (_) async {},
                    ),
                  ),
                ),
                child: const Text('Compose'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Compose'));
      await tester.pumpAndSettle();
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.controller.replaceText(
        0,
        0,
        'Unfinished idea',
        const TextSelection.collapsed(offset: 15),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Discard unsaved note changes?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        editor.controller.document.toPlainText(),
        contains('Unfinished idea'),
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.text('Compose'), findsOneWidget);
      expect((await tester.runAsync(() => store.all('notes')))!, isEmpty);
      expect(calls, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
