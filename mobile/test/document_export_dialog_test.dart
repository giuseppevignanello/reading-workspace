import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/l10n/app_language.dart';
import 'package:mobile/l10n/app_localizations.dart';
import 'package:mobile/widgets/document_export_dialog.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late LocalStore store;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
  });
  tearDown(() async => store.db.close());

  for (final language in ['en', 'it', 'ca', 'es']) {
    for (final scale in [1.0, 1.6]) {
      testWidgets('export formats fit at 320px in $language at $scale scale', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final client = MockClient(
          (_) => throw StateError('Unexpected transport'),
        );
        addTearDown(client.close);
        final repo = WorkspaceRepository(WorkspaceApi(client: client), store);
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            supportedLocales: AppLanguage.locales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showDocumentActions(context, repo, {
                    'id': 1,
                    'title': 'Saved document',
                    'body': 'Preserved text',
                  }),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(
          find.text(translate(language, 'Download document')),
          findsOneWidget,
        );
        expect(
          find.text(translate(language, 'Share document')),
          findsOneWidget,
        );
        await tester.tap(
          find.text(
            translate(
              language,
              scale == 1.0 ? 'Download document' : 'Share document',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final dropdown = find.byType(DropdownButtonFormField<String>);
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final docLabel = translate(language, 'DOC (Word-compatible RTF)');
        await tester.tap(find.text(docLabel).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester
              .widget<DropdownButton<String>>(
                find.byType(DropdownButton<String>),
              )
              .value,
          'doc',
        );
        await tester.tap(find.text(translate(language, 'Cancel')));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
