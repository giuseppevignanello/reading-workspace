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

  testWidgets(
    'settings exposes local backup actions without service or account UI',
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
      await tester.pumpAndSettle();
      expect(find.text('Export all local data'), findsOneWidget);
      expect(find.text('Import local backup'), findsOneWidget);
      expect(find.text('Open a previous local workspace'), findsOneWidget);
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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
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
      expect(find.text('All saved sources'), findsNothing);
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
      expect(find.text('All saved sources'), findsOneWidget);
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
  testWidgets('cold and warm shares remain visible on Home and can be opened', (
    tester,
  ) async {
    ReceiveSharingIntent.setMockValues(
      initialMedia: [
        SharedMediaFile(
          path: 'Article https://example.com/cold',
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
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(SwitchListTile, 'Dark theme'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 80));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SourceReader))).brightness,
        Brightness.dark,
      );
      await tester.pageBack();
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
}
