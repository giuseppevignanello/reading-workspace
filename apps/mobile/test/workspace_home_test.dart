import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/data/app_appearance.dart';
import 'package:mobile/widgets/workspace_home.dart';

void main() {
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
      await tester.tap(find.text('Import file'));
      expect(links, 1);
      expect(imports, 1);
      expect(tester.takeException(), isNull);
      await show(populated: true);
      await tester.tap(find.text('Resume reading'));
      expect(opened, 1);
      await tester.ensureVisible(find.text('View library'));
      await tester.tap(find.text('View library'));
      expect(library, 1);
      await tester.ensureVisible(find.text('View all'));
      await tester.tap(find.text('View all'));
      expect(documents, 1);
      await tester.ensureVisible(find.text('An idea'));
      await tester.tap(find.text('An idea'));
      expect(edited, 1);
      expect(tester.takeException(), isNull);
    });
  }
}
