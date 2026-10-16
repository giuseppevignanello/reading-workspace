import 'package:flutter_quill/flutter_quill.dart' as q;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/widgets/note_editor.dart';

void main() {
  final cases = jsonDecode(
    File('../../fixtures/note-formatting.json').readAsStringSync(),
  ) as List;
  for (final example in cases) {
    test('portable visual document: ${example['name']}', () {
      final document = noteDocument(example['body']);
      expect(document.toPlainText(), '${example['plain']}\n');
      if (example['mark'] != null) {
        expect(
          document.toDelta().toJson().any(
            (op) => op['attributes']?[example['mark']] == true,
          ),
          true,
        );
      }
      document.close();
    });
  }
  testWidgets(
    'visual editor applies and removes bold without showing Markdown markers',
    (tester) async {
      final controller = TextEditingController(text: '😀 café');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteTextEditor(controller: controller, label: 'Source note'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.updateSelection(
        const TextSelection(baseOffset: 3, extentOffset: 7),
        q.ChangeSource.local,
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Bold'));
      await tester.pumpAndSettle();
      expect(rich.document.toPlainText(), '😀 café\n');
      expect(rich.getSelectionStyle().attributes['bold']?.value, true);
      expect(controller.text, contains('**café**'));
      await tester.tap(find.byTooltip('Italic'));
      await tester.pumpAndSettle();
      expect(rich.getSelectionStyle().attributes['italic']?.value, true);
      await tester.tap(find.byTooltip('Bold'));
      await tester.pumpAndSettle();
      expect(rich.getSelectionStyle().attributes['bold'], isNull);
      expect(rich.getSelectionStyle().attributes['italic']?.value, true);
      expect(rich.document.toPlainText(), '😀 café\n');
    },
  );
  testWidgets(
    'existing notes load visually without rewriting body or parsing HTML',
    (tester) async {
      const body = '**old**\n<img src=x onerror=alert(1)>';
      final controller = TextEditingController(text: body);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteTextEditor(controller: controller, label: 'Source note'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      expect(
        rich.document.toPlainText(),
        'old\n<img src=x onerror=alert(1)>\n',
      );
      expect(controller.text, body);
      expect(
        rich.document.toDelta().toJson().first['attributes']['bold'],
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('safe blocks render lists, headings and literal HTML as text', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: NoteBody(
            '## Title\n***both***\n~~old~~ `code`\n- one\n- two\n3. third\n> quotation\n<img src=x onerror=alert(1)>',
          ),
        ),
      ),
    );
    expect(find.text('Title'), findsOneWidget);
    expect(find.text('both'), findsOneWidget);
    expect(find.text('<img src=x onerror=alert(1)>'), findsOneWidget);
    final both = tester.widget<Text>(find.text('both'));
    final span = (both.textSpan! as TextSpan).children![1] as TextSpan;
    expect(span.style!.fontWeight, FontWeight.bold);
    expect(span.style!.fontStyle, FontStyle.italic);
    expect(tester.takeException(), isNull);
  });
}
