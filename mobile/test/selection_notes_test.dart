import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/reader_annotations.dart';
import 'package:mobile/widgets/reader_text.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

void main() {
  test('source ranges project across Unicode, reflow and omitted text', () {
    const source = 'Header\n😀 inter\u00adna-\r\ntional end';
    final view = ReaderText(
      source,
      reflow: true,
      omitted: [(start: 0, end: 7)],
    );
    expect(view.text, '😀 international end');
    final rawStart = 'Header\n😀 '.runes.length;
    final rawEnd = 'Header\n😀 inter\u00adna-\r\ntional'.runes.length;
    expect(view.displayRange(rawStart, rawEnd), (start: 3, end: 16));
    expect(view.selection(3, 16)!.quote, 'inter\u00adna-\r\ntional');
    expect(view.displayRange(0, 6), isNull);
    expect(view.displayRange(-1, 2), isNull);
    expect(view.displayRange(3, source.runes.length + 1), isNull);
    expect(view.displayRange(3, 3), isNull);
    expect(view.displayRange(7, 8), (start: 0, end: 2));
  });

  for (final dark in [false, true]) {
    testWidgets(
      'note references keep icons without painting text, dark=$dark',
      (tester) async {
        final note = {'id': 1, 'body': 'Thought'};
        Map<String, dynamic>? opened;
        Widget content(bool highlighted) => MaterialApp(
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          home: Scaffold(
            body: ReaderAnnotations(
              selectable: const SelectableText('One two three'),
              annotations: [
                if (highlighted) const ReaderAnnotation(0, 7),
                ReaderAnnotation(4, 7, note: note),
              ],
              onOpenNote: (value) => opened = value,
            ),
          ),
        );
        await tester.pumpWidget(content(true));
        // The explicit overlapping highlight paints the text before removal.
        final highlightedSpan = tester
            .widget<SelectableText>(find.byType(SelectableText))
            .textSpan!;
        expect(
          highlightedSpan.children!
              .whereType<TextSpan>()
              .singleWhere((s) => s.text == 'two')
              .style
              ?.backgroundColor,
          const Color(0xffffd966),
        );
        // Removing it leaves only the reference icon, with no background.
        await tester.pumpWidget(content(false));
        final span = tester
            .widget<SelectableText>(find.byType(SelectableText))
            .textSpan!;
        expect(span.toPlainText(), 'One two three');
        final parts = span.children!.cast<TextSpan>();
        expect(
          parts.singleWhere((s) => s.text == 'two').style?.backgroundColor,
          isNull,
        );
        expect(parts.singleWhere((s) => s.text == 'two').style?.color, isNull);
        expect(
          parts.singleWhere((s) => s.text == 'One ').style?.backgroundColor,
          isNull,
        );
        expect(
          parts.singleWhere((s) => s.text == ' three').style?.backgroundColor,
          isNull,
        );
        await tester.tap(find.byTooltip('Open note'));
        expect(opened, same(note));
      },
    );
  }

  testWidgets(
    'overlapping marks retain selectable text and expose every note',
    (tester) async {
      final opened = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 350,
              child: ReaderAnnotations(
                selectable: const SelectableText('One two three'),
                annotations: const [
                  ReaderAnnotation(0, 7),
                  ReaderAnnotation(
                    4,
                    7,
                    note: {'id': 1, 'body': 'First thought'},
                  ),
                  ReaderAnnotation(
                    4,
                    13,
                    note: {'id': 2, 'body': 'Second thought'},
                  ),
                ],
                searchRange: (start: 8, end: 13),
                onOpenNote: (n) => opened.add(n['id'] as int),
              ),
            ),
          ),
        ),
      );
      final text = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(text.textSpan!.toPlainText(), 'One two three');
      expect(find.byTooltip('Open 2 notes'), findsOneWidget);
      await tester.tap(find.byTooltip('Open 2 notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Second thought'));
      await tester.pumpAndSettle();
      expect(opened, [2]);
      expect(tester.takeException(), isNull);
    },
  );

  for (final pages in [false, true]) {
    testWidgets(
      'native selection menu saves and reopens a precise note, pages=$pages',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(430, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const raw =
            '😀 An inter\u00adna-\ntional example with a final sentence.';
        final document = <String, dynamic>{
          'id': -1,
          'title': 'Source',
          'type': 'text',
          'content_hash': 'original',
          'passages': [
            {'id': 'p0', 'type': 'p', 'text': raw},
          ],
        };
        final store = ReaderStore(
          document,
          preferences: {'reader_mode': pages ? 'pages' : 'scroll'},
        );
        var requests = 0;
        final api = WorkspaceApi(
          client: MockClient((_) async {
            requests++;
            throw StateError('No transport');
          }),
        );
        addTearDown(api.client.close);
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(
              document: document,
              repo: ReaderRepository(api, store),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final finder = find.byType(SelectableText).hitTestable().first;
        final selectable = tester.widget<SelectableText>(finder);
        final shown = selectable.data!;
        const selected = 'inter\u00adna-\ntional';
        expect(shown, raw);
        final start = shown.indexOf(selected);
        final editableFinder = find.descendant(
          of: finder,
          matching: find.byType(EditableText),
        );
        final state = tester.state<EditableTextState>(editableFinder);
        state.widget.focusNode.requestFocus();
        await tester.pump();
        state.userUpdateTextEditingValue(
          TextEditingValue(
            text: shown,
            selection: TextSelection(
              baseOffset: start,
              extentOffset: start + selected.length,
            ),
          ),
          SelectionChangedCause.longPress,
        );
        await tester.pump();
        final menu = selectable.contextMenuBuilder!(
          tester.element(finder),
          state,
        ) as AdaptiveTextSelectionToolbar;
        expect(
          menu.buttonItems!.any((b) => b.type == ContextMenuButtonType.copy),
          isTrue,
        );
        expect(menu.buttonItems!.any((b) => b.label == 'Highlight'), isTrue);
        menu.buttonItems!.firstWhere((b) => b.label == 'Add note').onPressed!();
        await tester.pumpAndSettle();
        final editor = tester
            .widget<q.QuillEditor>(find.byType(q.QuillEditor))
            .controller;
        editor.replaceText(
          0,
          0,
          'Specific thought',
          const TextSelection.collapsed(offset: 16),
        );
        await tester.pump();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();
        final note = store.notes.single;
        final ref = note['metadata_json']['source_reference'];
        expect(ref['quoted_text'], 'inter\u00adna-\ntional');
        expect(ref['locator_json']['start'], 5);
        expect(ref['content_hash'], 'original');
        await tester.tap(find.byTooltip('Close editor'));
        await tester.pumpAndSettle();
        final marked = tester.widget<SelectableText>(
          find.byType(SelectableText).hitTestable().first,
        );
        expect(marked.textSpan!.toPlainText(), shown);
        expect(
          marked.textSpan!.children!
              .whereType<TextSpan>()
              .singleWhere((s) => s.text == selected)
              .style
              ?.backgroundColor,
          isNull,
        );
        await tester.tap(find.byTooltip('Open note').hitTestable().first);
        await tester.pumpAndSettle();
        expect(find.text('Update note'), findsOneWidget);
        expect(
          tester
              .widget<q.QuillEditor>(find.byType(q.QuillEditor))
              .controller
              .document
              .toPlainText(),
          'Specific thought\n',
        );
        expect(store.notes.length, 1);
        expect(note['document_id'], -1);
        expect(document['passages'][0]['text'], raw);
        expect(requests, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      },
    );
  }
}
