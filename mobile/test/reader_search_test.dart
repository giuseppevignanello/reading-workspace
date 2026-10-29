import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/reader_search.dart';
import 'package:mobile/widgets/reader_text.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

void main() {
  test(
    'literal case-insensitive search respects display and source offsets',
    () {
      final display = ReaderText(
        '😀 Inter\u00adna-\ntional INTERNATIONAL [a.b]',
        reflow: true,
      );
      final results = findReaderOccurrences({'p': display}, 'international');
      expect(results.length, 2);
      expect(results.first.start, 3);
      final raw = display.selection(results.first.start, results.first.end)!;
      expect(raw.start, 2);
      expect(raw.quote, 'Inter\u00adna-\ntional');
      expect(findReaderOccurrences({'p': display}, '[a.b]').length, 1);
      expect(findReaderOccurrences({'p': display}, ' '), isEmpty);
      expect(findReaderOccurrences({'p': display}, 'absent'), isEmpty);
      expect(findReaderOccurrences({'p': ReaderText('aaaa')}, 'aa').length, 2);
    },
  );
  for (final pages in [false, true]) {
    testWidgets('jump inside distant long passage, pages=$pages', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(430, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final body =
          '${'Earlier lines of this paragraph. ' * 180}😀 international target\n    Indented continuation ${'Following text. ' * 35}';
      final document = <String, dynamic>{
        'id': -1,
        'title': 'Search source',
        'type': 'text',
        'passages': [
          for (var i = 0; i < 80; i++)
            {'id': 'p$i', 'type': 'p', 'text': 'Ordinary passage $i. ' * 3},
          {'id': 'target', 'type': 'p', 'text': body},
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
      final store = ReaderStore(
        document,
        preferences: {'reader_mode': pages ? 'pages' : 'scroll'},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: document,
            repo: ReaderRepository(api, store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Find in text'));
      await tester.tap(find.text('Find in text'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'missing');
      await tester.pumpAndSettle();
      expect(find.text('No occurrences found.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'INTERNATIONAL');
      await tester.pumpAndSettle();
      expect(find.text('1 occurrence'), findsOneWidget);
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderSearchSheet), findsNothing);
      final highlighted = find.byWidgetPredicate(
        (w) =>
            w is SelectableText &&
            w.textSpan != null &&
            w.textSpan!.toPlainText().contains('international'),
      );
      expect(highlighted, findsOneWidget);
      final editable = tester.state<EditableTextState>(
        find.descendant(of: highlighted, matching: find.byType(EditableText)),
      );
      final shown = editable.widget.controller.text;
      final caret = editable.renderEditable.getLocalRectForCaret(
        TextPosition(offset: shown.indexOf('international')),
      );
      final position = editable.renderEditable.localToGlobal(caret.center);
      expect(position.dy, greaterThan(50));
      expect(position.dy, lessThan(700));
      expect(document['passages'].last['text'], body);
      expect(store.progress, isNull);
      expect(store.notes, isEmpty);
      expect(requests, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
  }
}
