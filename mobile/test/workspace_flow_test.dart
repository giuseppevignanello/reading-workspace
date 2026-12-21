import 'dart:convert';

import 'package:mobile/l10n/app_language.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/app_appearance.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/main.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late LocalStore store;
  late WorkspaceRepository repo;
  late StreamController<List<SharedMediaFile>> shares;
  var backendCalls = 0;
  final html =
      '<!doctype html><html lang=en><head><title>Captured article</title>'
      '<script defer src=/app.js></script></head><body><article class=story>'
      '${List.generate(8, (i) => '<p>Paragraph $i describes reading and preserving useful original sources in a personal research library.').join()}'
      '</article></body></html>';
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    appAppearance.value = ThemeMode.light;
    appLanguage.value = 'system';
    shares = StreamController<List<SharedMediaFile>>();
    ReceiveSharingIntent.setMockValues(
      initialMedia: [],
      mediaStream: shares.stream,
    );
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    backendCalls = 0;
    repo = WorkspaceRepository(
      WorkspaceApi(
        client: MockClient((_) async {
          backendCalls++;
          throw StateError('Backend forbidden');
        }),
      ),
      store,
      content: LocalContent(
        sourceClient: MockClient(
          (_) async =>
              http.Response(html, 200, headers: {'content-type': 'text/html'}),
        ),
      ),
    );
  });
  tearDown(() async {
    await shares.close();
    await store.db.close();
    repo.api.client.close();
  });
  Future<void> until(WidgetTester tester, bool Function() ready) async {
    for (var i = 0; i < 100 && !ready(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(ready(), isTrue);
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
  }

  testWidgets('creating a document opens its editor and retains local edits', (
    tester,
  ) async {
    await tester.pumpWidget(ReadingApp(repository: repo));
    await until(tester, () => find.byType(NavigationBar).evaluate().isNotEmpty);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Documents'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create empty document'));
    await until(
      tester,
      () => find
          .widgetWithText(TextField, 'Document title')
          .evaluate()
          .isNotEmpty,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Document title'),
      'New local draft',
    );
    await tester.tap(find.text('Save'));
    await until(
      tester,
      () => find
          .widgetWithText(ListTile, 'New local draft')
          .evaluate()
          .isNotEmpty,
    );
    expect(find.text('New local draft'), findsOneWidget);
    final notes = await tester.runAsync(() => store.all('notes'));
    expect(notes, hasLength(1));
    expect(notes!.single['title'], 'New local draft');
    expect(notes.single['metadata_json']['kind'], 'draft');
    expect(backendCalls, 0);
    await finish(tester);
  });

  testWidgets('general search opens and marks the matching phrase locally', (
    tester,
  ) async {
    final source = (await tester.runAsync(
      () => repo.importLocal(
        Uint8List.fromList(
          utf8.encode('😀 Opening paragraph.\n\nThe needle phrase is here.'),
        ),
        'Search fixture.txt',
      ),
    ))!;
    final before = await tester.runAsync(
      () => store.get('documents', source['id']),
    );
    await tester.pumpWidget(ReadingApp(repository: repo));
    await until(tester, () => find.byType(NavigationBar).evaluate().isNotEmpty);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'needle phrase');
    await until(
      tester,
      () => find
          .widgetWithText(ListTile, 'Search fixture.txt')
          .evaluate()
          .isNotEmpty,
    );
    await tester.tap(find.widgetWithText(ListTile, 'Search fixture.txt'));
    await until(tester, () => find.byType(SourceReader).evaluate().isNotEmpty);
    await until(
      tester,
      () => find
          .byWidgetPredicate((w) => w is SelectableText && w.textSpan != null)
          .evaluate()
          .isNotEmpty,
    );
    final marked = <String>[];
    for (final text in tester.widgetList<SelectableText>(
      find.byType(SelectableText),
    )) {
      text.textSpan?.visitChildren((span) {
        if (span is TextSpan &&
            span.style?.backgroundColor == const Color(0xffffd966)) {
          marked.add(span.text ?? '');
        }
        return true;
      });
    }
    expect(marked.join(), 'needle phrase');
    await tester.runAsync(() async {
      expect(await store.get('documents', source['id']), before);
      expect(await store.all('highlights'), isEmpty);
      expect(await store.all('notes'), isEmpty);
    });
    expect(backendCalls, 0);
    await finish(tester);
  });

  testWidgets('UI language changes in open settings and retains local notes', (
    tester,
  ) async {
    const speechChannel = MethodChannel('reading_workspace/local_speech');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(speechChannel, (_) async => []);
    addTearDown(() => messenger.setMockMethodCallHandler(speechChannel, null));
    tester.binding.platformDispatcher.localesTestValue = [
      const Locale('en', 'GB'),
    ];
    addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
    final note = (await tester.runAsync(
      () => repo.createNote('**Original** 😀 {v0}'),
    ))!;
    final before = await tester.runAsync(() => store.all('notes'));
    await tester.pumpWidget(ReadingApp(repository: repo));
    await until(tester, () => find.byType(NavigationBar).evaluate().isNotEmpty);
    expect(find.text('Original 😀 {v0}'), findsOneWidget);
    expect(find.text('Untitled note'), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    var current = 'system';
    for (final choice in [
      ('it', 'Italiano', 'Tema scuro', 'Lingua audio · letture e note'),
      ('ca', 'Català', 'Tema fosc', 'Idioma d’àudio · lectures i notes'),
      ('es', 'Español', 'Tema oscuro', 'Idioma de audio · lecturas y notas'),
      ('en', 'English', 'Dark theme', 'Audio language · all reading and notes'),
    ]) {
      await tester.tap(find.byKey(ValueKey(current)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(choice.$2).last);
      await tester.pumpAndSettle();
      expect(find.text(choice.$3), findsOneWidget);
      expect(find.text(choice.$4), findsOneWidget);
      expect(appLanguage.value, choice.$1);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      expect(
        await const FlutterSecureStorage().read(key: 'app_language'),
        choice.$1,
      );
      current = choice.$1;
    }
    tester.binding.platformDispatcher.localesTestValue = [const Locale('it')];
    await tester.pumpAndSettle();
    expect(find.text('Dark theme'), findsOneWidget);
    // The default follows changes in the phone's preferred-language list.
    await tester.runAsync(() => appLanguage.choose('system'));
    tester.binding.platformDispatcher.localesTestValue = [
      const Locale('fr'),
      const Locale('ca', 'ES'),
    ];
    await tester.pumpAndSettle();
    expect(find.text('Tema fosc'), findsOneWidget);
    Navigator.of(tester.element(find.text('Tema fosc'))).pop();
    await tester.pumpAndSettle();
    expect(find.byTooltip('Configuració'), findsOneWidget);
    await tester.runAsync(() async {
      expect(await store.all('notes'), before);
      expect(
        (await store.get('notes', note['id']))!['body'],
        '**Original** 😀 {v0}',
      );
    });
    expect(backendCalls, 0);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets(
    'settings exposes local backups and Premium without in-app accounts',
    (tester) async {
      const speechChannel = MethodChannel('reading_workspace/local_speech');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(speechChannel, (_) async => []);
      addTearDown(
        () => messenger.setMockMethodCallHandler(speechChannel, null),
      );
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.byType(NavigationBar).evaluate().isNotEmpty,
      );
      expect(find.byTooltip('Pending operations'), findsNothing);
      expect(find.byIcon(Icons.sync_problem), findsNothing);
      await tester.tap(find.byTooltip('Settings'));
      await until(
        tester,
        () =>
            find.text('Text size').evaluate().isNotEmpty &&
            tester
                    .widgetList<SwitchListTile>(
                      find.widgetWithText(
                        SwitchListTile,
                        'Hide repeated headers',
                      ),
                    )
                    .singleOrNull
                    ?.onChanged !=
                null,
      );
      expect(find.text('Export all local data'), findsOneWidget);
      expect(find.text('Import local backup'), findsOneWidget);
      expect(find.text('Open a previous local workspace'), findsOneWidget);
      expect(find.text('Quolivra Premium'), findsOneWidget);
      for (final element in find.byType(Text).evaluate()) {
        final text = element.widget as Text;
        expect(
          text.data ?? '',
          isNot(
            matches(
              RegExp(
                r'cloud|account|subscription|synchroniz|server|upgrade|sign.?in',
                caseSensitive: false,
              ),
            ),
          ),
        );
      }
      expect(backendCalls, 0);
      await finish(tester);
    },
  );

  testWidgets(
    'Collections replaces AI and shares local collection creation with Library',
    (tester) async {
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.byType(NavigationBar).evaluate().isNotEmpty,
      );
      expect(find.widgetWithText(NavigationDestination, 'AI'), findsNothing);
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Collections'),
      );
      await tester.pumpAndSettle();
      expect(find.text('All saved texts'), findsNothing);
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        '  Research  ',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Create'));
      await until(
        tester,
        () =>
            find.text('Research').evaluate().isNotEmpty &&
            find.text('New collection').evaluate().isEmpty,
      );
      expect(tester.takeException(), isNull);
      await tester.runAsync(() async {
        expect((await store.all('collections')).single['name'], 'Research');
      });
      await tester.tap(find.widgetWithText(NavigationDestination, 'Library'));
      await tester.pumpAndSettle();
      expect(find.text('All saved texts'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Research'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Research'), findsOneWidget);
      await tester.tap(find.text('New'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Discard me',
      );
      await tester.tapAt(const Offset(5, 80));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('New collection'), findsNothing);
      await tester.runAsync(() async {
        expect((await store.all('collections')).length, 1);
      });
      expect(backendCalls, 0);
      await finish(tester);
    },
  );

  testWidgets(
    'add menu saves pasted URL, shows source and opens extracted article without backend',
    (tester) async {
      final download = Completer<http.Response>();
      repo = WorkspaceRepository(
        repo.api,
        store,
        content: LocalContent(sourceClient: MockClient((_) => download.future)),
      );
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.byTooltip('Add document or link').evaluate().isNotEmpty,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byIcon(Icons.upload_file),
        ),
        findsNothing,
      );
      await tester.tap(find.byTooltip('Add document or link'));
      await tester.pumpAndSettle();
      expect(find.text('Upload Document'), findsOneWidget);
      await tester.tap(find.text('Save Link'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Article URL'),
        'https://example.com/manual',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await until(
        tester,
        () =>
            find.text('example.com').evaluate().isNotEmpty &&
            find.text('Save a link').evaluate().isEmpty,
      );
      await tester.runAsync(() async {
        expect(
          (await store.all('documents')).single['extraction_status'],
          'queued',
        );
      });
      download.complete(
        http.Response(html, 200, headers: {'content-type': 'text/html'}),
      );
      await until(
        tester,
        () => find.text('Captured article').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Captured article'));
      await until(
        tester,
        () =>
            find.byType(SourceReader).evaluate().isNotEmpty &&
            find.textContaining('Paragraph 0').evaluate().isNotEmpty,
      );
      expect(backendCalls, 0);
      await tester.runAsync(() async {
        expect(await store.meta('active_reader'), isNotNull);
      });
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        expect(await store.meta('active_reader'), isNull);
      });
      await finish(tester);
    },
  );
  testWidgets('unsupported cold shares show an error after startup', (
    tester,
  ) async {
    ReceiveSharingIntent.setMockValues(
      initialMedia: [
        SharedMediaFile(
          path: 'Article title without a URL',
          type: SharedMediaType.text,
        ),
      ],
      mediaStream: shares.stream,
    );
    await tester.pumpWidget(ReadingApp(repository: repo));
    await until(
      tester,
      () => find.textContaining('No web link was found').evaluate().isNotEmpty,
    );
    expect(tester.takeException(), isNull);
    expect(backendCalls, 0);
    await finish(tester);
  });
  testWidgets('unsupported shares show an error that survives resume', (
    tester,
  ) async {
    await tester.pumpWidget(ReadingApp(repository: repo));
    await until(
      tester,
      () => find.text('Your library starts here').evaluate().isNotEmpty,
    );
    shares.add([
      SharedMediaFile(
        path: '/cache/chrome-preview.png',
        type: SharedMediaType.image,
      ),
    ]);
    const message = 'No web link was found in the shared content.';
    await until(tester, () => find.text(message).evaluate().isNotEmpty);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    expect(find.textContaining(message), findsOneWidget);
    await tester.runAsync(
      () async => expect(await store.all('documents'), isEmpty),
    );
    expect(backendCalls, 0);
    await finish(tester);
  });
  testWidgets('cold and warm shares remain visible on Home and can be opened', (
    tester,
  ) async {
    ReceiveSharingIntent.setMockValues(
      initialMedia: [
        SharedMediaFile(
          path: 'Article https://user:secret@example.com https://example.com/cold',
          type: SharedMediaType.text,
        ),
      ],
      mediaStream: shares.stream,
    );
    await tester.pumpWidget(ReadingApp(repository: repo));
    await until(
      tester,
      () => find.text('Captured article').evaluate().isNotEmpty,
    );
    shares.add([
      SharedMediaFile(
        path: 'https://example.com/warm',
        type: SharedMediaType.url,
      ),
    ]);
    await until(
      tester,
      () => find.text('Captured article').evaluate().length == 2,
    );
    expect(find.text('Recently saved'), findsOneWidget);
    await tester.tap(find.text('Captured article').first);
    await until(
      tester,
      () => find.textContaining('Paragraph 0').evaluate().isNotEmpty,
    );
    shares.add([
      SharedMediaFile(
        path: 'https://example.com/from-reader',
        type: SharedMediaType.url,
      ),
    ]);
    await until(
      tester,
      () =>
          find.text('Recently saved').evaluate().isNotEmpty &&
          find.text('Captured article').evaluate().length == 3,
    );
    expect(find.byType(SourceReader), findsNothing);
    expect(backendCalls, 0);
    await finish(tester);
  });
  testWidgets(
    'startup resumes an interrupted queued article and opens its saved content',
    (tester) async {
      await tester.runAsync(
        () => repo.capture('https://example.com/interrupted', extract: false),
      );
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.text('Captured article').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Captured article'));
      await until(
        tester,
        () => find.textContaining('Paragraph 0').evaluate().isNotEmpty,
      );
      expect(backendCalls, 0);
      await finish(tester);
    },
  );
  testWidgets(
    'Recently saved orders captures by timestamp rather than negative local IDs',
    (tester) async {
      await tester.runAsync(() async {
        for (var i = 0; i < 10; i++) {
          await store.put('documents', {
            'id': -i - 1,
            'title': 'Capture $i',
            'captured_at': '2026-10-${(i + 1).toString().padLeft(2, '0')}',
            'type': 'text',
            'extraction_status': 'ready',
            'reading_status': 'unread',
          });
        }
      });
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(tester, () => find.text('Capture 9').evaluate().isNotEmpty);
      expect(find.text('Capture 0'), findsNothing);
      expect(find.text('Capture 1'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Capture 9')).dy,
        lessThan(tester.getTopLeft(find.text('Capture 8')).dy),
      );
      await finish(tester);
    },
  );
  testWidgets(
    'an incoming cold share takes priority over the previous reader',
    (tester) async {
      await tester.runAsync(() async {
        await store.put('documents', {
          'id': -1,
          'title': 'Previous source',
          'type': 'text',
          'passages': [],
        });
        await store.setActiveReader(-1);
      });
      ReceiveSharingIntent.setMockValues(
        initialMedia: [
          SharedMediaFile(
            path: 'https://example.com/incoming',
            type: SharedMediaType.url,
          ),
        ],
        mediaStream: shares.stream,
      );
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.text('Captured article').evaluate().isNotEmpty,
      );
      expect(find.byType(SourceReader), findsNothing);
      await finish(tester);
    },
  );
  testWidgets(
    'startup restores active document; deliberate exit clears marker and global theme survives navigation',
    (tester) async {
      await tester.runAsync(() async {
        await store.put('documents', {
          'id': -1,
          'title': 'Resume source',
          'type': 'text',
          'extraction_status': 'ready',
          'passages': [
            {'id': 'p0', 'type': 'p', 'text': 'First passage'},
            {'id': 'p1', 'type': 'p', 'text': 'Second passage'},
          ],
        });
        await store.setActiveReader(-1);
        await store.saveReaderPosition(-1, {'passage_id': 'p1', 'fraction': 0});
      });
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () =>
            find.byType(SourceReader).evaluate().isNotEmpty &&
            find.text('Second passage').evaluate().isNotEmpty,
      );
      await tester.runAsync(
        () => tester.tap(find.byTooltip('Reading settings')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Dark theme'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 80));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SourceReader))).brightness,
        Brightness.dark,
      );
      await tester.runAsync(() => tester.pageBack());
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Recently saved'))).brightness,
        Brightness.dark,
      );
      await tester.runAsync(() async {
        expect(await store.meta('active_reader'), isNull);
        await appAppearance.load();
        expect(appAppearance.value, ThemeMode.dark);
      });
      expect(backendCalls, 0);
      await finish(tester);
    },
  );
  testWidgets(
    'external sources open a notebook from onboarding, library and Documents before the first note',
    (tester) async {
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.text('Source without a file').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Source without a file'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Paper source');
      await tester.tap(find.text('Create notebook'));
      await until(
        tester,
        () => find.text('Source notebook').evaluate().isNotEmpty,
      );
      expect(find.byType(SourceReader), findsNothing);
      expect(find.text('New note'), findsOneWidget);
      await tester.pageBack();
      await until(
        tester,
        () => find.text('Recently saved').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Paper source'));
      await until(
        tester,
        () => find.text('Source notebook').evaluate().isNotEmpty,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Documents').last);
      await tester.pumpAndSettle();
      expect(find.text('Paper source — notes'), findsOneWidget);
      await tester.tap(find.text('Paper source — notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open notebook'));
      await until(
        tester,
        () => find.text('Source notebook').evaluate().isNotEmpty,
      );
      expect(backendCalls, 0);
      expect(tester.takeException(), isNull);
      await finish(tester);
    },
  );
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('workspace destinations fit narrow large-text layouts: $mode', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      appAppearance.value = mode;
      await tester.runAsync(() async {
        await repo.createDraft(
          title: 'A writing document with a long descriptive title',
        );
        await repo.createExternalSource(
          'A paper source with a long descriptive title',
        );
        await repo.createCollection('Research and reading');
      });
      await tester.pumpWidget(ReadingApp(repository: repo));
      await until(
        tester,
        () => find.byType(NavigationBar).evaluate().isNotEmpty,
      );
      for (final destination in [
        'Documents',
        'Search',
        'Collections',
        'Library',
      ]) {
        await tester.tap(
          find.widgetWithText(NavigationDestination, destination),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: destination);
        await tester.drag(find.byType(ListView).first, const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$destination scrolled');
      }
      expect(backendCalls, 0);
      await tester.runAsync(() async {
        expect(
          (await store.all('collections')).single['name'],
          'Research and reading',
        );
        expect(
          (await store.all('documents')).single['title'],
          'A paper source with a long descriptive title',
        );
        expect(
          (await store.all('notes')).single['title'],
          'A writing document with a long descriptive title',
        );
      });
      await finish(tester);
    });
  }
}
