import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

void main() {
  testWidgets(
    'reader modes are a single persisted choice and notes dismiss outside',
    (tester) async {
      final document = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Interaction fixture',
        'passages': [
          {'id': 'one', 'text': 'Readable source text for taking notes.'},
        ],
      };
      var backendCalls = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          backendCalls++;
          throw StateError('Backend forbidden');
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
      await tester.tap(find.byTooltip('Add note here'));
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsNWidgets(3));
      await tester.tap(find.byType(SelectableText).first);
      await tester.pumpAndSettle();
      expect(find.byType(FloatingActionButton), findsOneWidget);
      // A subsequent inside tap still opens the note editor.
      await tester.tap(find.byTooltip('Add note here'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithIcon(FloatingActionButton, Icons.edit_note).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(Drawer), findsOneWidget);
      await tester.tapAt(const Offset(5, 80));
      await tester.pumpAndSettle();
      for (final mode in {
        'Page turning': 'pages',
        'Speed reading': 'speed',
        'Guided reading': 'guided',
        'Vertical scrolling': 'scroll',
      }.entries) {
        await tester.tap(find.byTooltip('Reading settings'));
        await tester.pumpAndSettle();
        final group = tester.widget<RadioGroup<String>>(
          find.byType(RadioGroup<String>),
        );
        expect(group.groupValue, store.metadata['reader_mode'] ?? 'scroll');
        expect(find.byType(RadioListTile<String>), findsNWidgets(4));
        final tile = find.widgetWithText(RadioListTile<String>, mode.key);
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(store.metadata['reader_mode'], mode.value);
      }
      expect(store.notes, isEmpty);
      expect(
        document['passages'][0]['text'],
        'Readable source text for taking notes.',
      );
      expect(backendCalls, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
