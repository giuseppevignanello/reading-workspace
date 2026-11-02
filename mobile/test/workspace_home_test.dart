import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mobile/l10n/app_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/app_appearance.dart';
import 'package:mobile/widgets/workspace_home.dart';

void main() {
  testWidgets(
    'note cards show localized body previews, preserve empty notes and show writing documents separately',
    (tester) async {
      tester.view.physicalSize = const Size(360, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final notes = [
        {
          'id': 1,
          'title': 'Legacy title kept in storage',
          'body': '**An idea** 😀',
        },
        {'id': 2, 'body': '  \n  '},
        {
          'id': 3,
          'title': 'A writing document',
          'body': 'Draft body',
          'metadata_json': {'kind': 'draft'},
        },
      ];
      for (final locale in [
        ('en', 'Empty note'),
        ('it', 'Nota vuota'),
        ('ca', 'Nota buida'),
        ('es', 'Nota vacía'),
      ]) {
        int? opened;
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(locale.$1),
            supportedLocales: AppLanguage.locales,
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: WorkspaceHome(
                    documents: const [
                      {'id': 4, 'title': 'Saved source'},
                    ],
                    notes: notes,
                    documentList: (_) => const SizedBox(),
                    onOpen: (_) {},
                    onNote: (note) => opened = note['id'] as int,
                    onLibrary: () {},
                    onDocuments: () {},
                    onAddLink: () {},
                    onImport: () {},
                    busy: false,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('An idea 😀'), findsOneWidget);
        expect(find.text(locale.$2), findsOneWidget);
        expect(find.text('Legacy title kept in storage'), findsNothing);
        expect(find.text('A writing document'), findsOneWidget);
        expect(find.text('Draft body'), findsOneWidget);
        await tester.ensureVisible(find.text('An idea 😀'));
        await tester.tap(find.text('An idea 😀'));
        expect(opened, 1);
        expect(notes.first['title'], 'Legacy title kept in storage');
        expect(notes.first['body'], '**An idea** 😀');
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'recent local documents and notes retain source provenance and open exact records',
    (tester) async {
      tester.view.physicalSize = const Size(360, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final notes = <Map<String, dynamic>>[
        {'id': -1, 'body': 'Oldest note'},
        {'id': -2, 'body': 'Linked note', 'document_id': 10},
        {
          'id': -3,
          'body': 'Historical note',
          'metadata_json': {
            'source_reference': {'title': 'Preserved source 😀'},
          },
        },
        {'id': -4, 'body': 'Independent note'},
        for (var i = 5; i <= 8; i++)
          {
            'id': -i,
            'title': 'Writing $i',
            'body': 'Draft $i',
            'metadata_json': {'kind': 'draft'},
          },
      ];
      int? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WorkspaceHome(
                documents: const [
                  {'id': 10, 'title': 'Live source title'},
                ],
                notes: notes,
                documentList: (_) => const SizedBox(),
                onOpen: (_) {},
                onNote: (record) => opened = record['id'] as int,
                onLibrary: () {},
                onDocuments: () {},
                onAddLink: () {},
                onImport: () {},
                busy: false,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Writing 5'), findsNothing);
      expect(find.text('Oldest note'), findsNothing);
      expect(find.text('Live source title'), findsOneWidget);
      expect(find.text('Preserved source 😀'), findsOneWidget);
      final titles = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .whereType<String>()
          .toList();
      expect(
        titles.indexOf('Writing 8'),
        lessThan(titles.indexOf('Writing 6')),
      );
      expect(
        titles.indexOf('Independent note'),
        lessThan(titles.indexOf('Linked note')),
      );
      await tester.ensureVisible(find.text('Writing 8'));
      await tester.tap(find.text('Writing 8'));
      expect(opened, -8);
      await tester.ensureVisible(find.text('Linked note'));
      await tester.tap(find.text('Linked note'));
      expect(opened, -2);
      expect(notes.first['id'], -1);
      expect(
        notes[2]['metadata_json']['source_reference']['title'],
        'Preserved source 😀',
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets('home actions and narrow large-text layout: $brightness', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      var links = 0,
          imports = 0,
          opened = 0,
          library = 0,
          documents = 0,
          edited = 0;
      Future<void> show({bool populated = false}) => tester.pumpWidget(
        MaterialApp(
          theme: workspaceTheme(brightness),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: WorkspaceHome(
                  documents: populated
                      ? [
                          {
                            'id': 1,
                            'title': 'A source with a longer title that wraps',
                            'type': 'text',
                            'reading_status': 'reading',
                          },
                        ]
                      : [],
                  notes: populated
                      ? [
                          {
                            'id': 2,
                            'title': 'An idea',
                            'body': 'A saved reflection',
                          },
                        ]
                      : [],
                  documentList: (_) => const Text('Saved sources'),
                  onOpen: (_) => opened++,
                  onNote: (_) => edited++,
                  onLibrary: () => library++,
                  onDocuments: () => documents++,
                  onAddLink: () => links++,
                  onImport: () => imports++,
                  busy: false,
                ),
              ),
            ),
          ),
        ),
      );
      await show();
      expect(find.text('Continue reading'), findsNothing);
      await tester.tap(find.text('Save a link'));
      await tester.ensureVisible(find.text('Import file'));
      await tester.tap(find.text('Import file'));
      expect(links, 1);
      expect(imports, 1);
      expect(tester.takeException(), isNull);
      await show(populated: true);
      await tester.ensureVisible(find.text('Resume reading'));
      await tester.tap(find.text('Resume reading'));
      expect(opened, 1);
      await tester.ensureVisible(find.text('View library'));
      await tester.tap(find.text('View library'));
      expect(library, 1);
      await tester.ensureVisible(find.text('View all'));
      await tester.tap(find.text('View all'));
      expect(documents, 1);
      await tester.ensureVisible(find.text('A saved reflection'));
      await tester.tap(find.text('A saved reflection'));
      expect(edited, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
