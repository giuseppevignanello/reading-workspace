import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mobile/data/app_appearance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/note_editor.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

class LoadingReaderStore extends ReaderStore {
  final ready = Completer<String?>();
  LoadingReaderStore(super.document);
  @override
  Future<String?> meta(String key) =>
      key == 'reader_mode' ? ready.future : super.meta(key);
}

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    appAppearance.value = ThemeMode.light;
  });
  testWidgets('first note saves before reader restoration finishes', (
    tester,
  ) async {
    final doc = <String, dynamic>{
      'id': -1,
      'title': 'A long source title ' * 120,
      'type': 'text',
      'passages': [
        {'id': 'p0', 'type': 'p', 'text': 'First source passage 😀'},
      ],
    };
    final store = LoadingReaderStore(doc);
    final api = WorkspaceApi(
      client: MockClient((_) async => throw StateError('No backend')),
    );
    addTearDown(api.client.close);
    await tester.pumpWidget(
      MaterialApp(
        home: SourceReader(document: doc, repo: ReaderRepository(api, store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Text note'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save note'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byType(q.QuillEditor));
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'My first note\n',
        selection: TextSelection.collapsed(offset: 13),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save note'))
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('Save note'));
    await tester.pumpAndSettle();
    expect(store.notes.single['body'], 'My first note');
    expect(
      store.notes.single['metadata_json']['source_reference']['locator_json'],
      {'passage_id': 'p0', 'start': 0, 'end': 22},
    );
    store.ready.complete(null);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });
  for (final pages in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets(
        'contextual drawer uses reader theme and explicit new/update modes, dark=$dark, pages=$pages',
        (tester) async {
          await tester.binding.setSurfaceSize(const Size(390, 844));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          final doc = <String, dynamic>{
            'id': -1,
            'title': 'Drawer source',
            'type': 'text',
            'passages': [
              for (var i = 0; i < 30; i++)
                {
                  'id': 'p$i',
                  'type': 'p',
                  'text': 'Passage $i ${'reading content ' * 25}',
                },
            ],
          };
          final store = ReaderStore(
            doc,
            preferences: {'reader_mode': pages ? 'pages' : 'scroll'},
          );
          Map<String, dynamic> note(int id, String passage, String body) => {
            'id': id,
            'document_id': -1,
            'body': body,
            'version': 1,
            'metadata_json': {
              'note_key': 'key$id',
              'source_reference': {
                'title': 'Drawer source',
                'quoted_text': 'Passage',
                'locator_json': {'passage_id': passage, 'start': 0, 'end': 7},
              },
            },
          };
          store.notes.addAll([
            note(-20, 'p0', 'Current thought'),
            note(-21, 'p0', 'Another thought'),
            note(-22, 'p29', 'Distant thought'),
          ]);
          final originalReference = store.notes.first['metadata_json'];
          var requests = 0;
          final api = WorkspaceApi(
            client: MockClient((_) async {
              requests++;
              throw StateError('No backend');
            }),
          );
          addTearDown(api.client.close);
          await tester.pumpWidget(
            MaterialApp(
              home: SourceReader(
                document: doc,
                repo: ReaderRepository(api, store),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (dark) {
            await tester.tap(find.byTooltip('Reading settings'));
            await tester.pumpAndSettle();
            await tester.tap(find.widgetWithText(SwitchListTile, 'Dark theme'));
            await tester.pumpAndSettle();
            await tester.tapAt(const Offset(5, 80));
            await tester.pumpAndSettle();
          }
          expect(
            tester.getSize(find.byType(FloatingActionButton)),
            const Size(56, 56),
          );
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Text note'));
          await tester.pumpAndSettle();
          final drawer = find.byType(Drawer);
          expect(
            Theme.of(tester.element(drawer)).brightness,
            dark ? Brightness.dark : Brightness.light,
          );
          expect(
            tester.widget<Drawer>(drawer).backgroundColor,
            dark ? const Color(0xff253229) : const Color(0xfffaf8f1),
          );
          expect(find.text('Current thought'), findsOneWidget);
          expect(find.text('Another thought'), findsOneWidget);
          expect(find.text('Distant thought'), findsNothing);
          expect(find.text('See reference'), findsNothing);
          expect(find.textContaining('All notes stay'), findsNothing);
          expect(
            tester.getTopLeft(find.text('All source notes')).dy,
            lessThan(tester.getTopLeft(find.byType(NoteTextEditor)).dy),
          );
          q.QuillController editor() => tester
              .widget<q.QuillEditor>(find.byType(q.QuillEditor))
              .controller;
          expect(editor().document.toPlainText(), '\n');
          expect(find.text('Save note'), findsOneWidget);
          editor().replaceText(
            0,
            0,
            'Unfinished new note',
            const TextSelection.collapsed(offset: 19),
          );
          await tester.pumpAndSettle();
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Save note'),
                )
                .onPressed,
            isNotNull,
          );
          // The keyboard must resize the writing viewport, never scroll it
          // behind the notebook previews or replace its controller/selection.
          final activeEditor = editor();
          await tester.tap(find.byType(q.QuillEditor));
          await tester.pump();
          final selection = activeEditor.selection;
          tester.view.viewInsets = FakeViewPadding(
            bottom: 320 * tester.view.devicePixelRatio,
          );
          addTearDown(tester.view.resetViewInsets);
          await tester.pumpAndSettle();
          expect(find.text('Current thought'), findsNothing);
          expect(editor(), same(activeEditor));
          expect(editor().selection, selection);
          expect(editor().document.toPlainText(), 'Unfinished new note\n');
          final viewport = tester.getRect(find.byType(q.QuillEditor));
          expect(viewport.height, greaterThan(100));
          expect(viewport.bottom, lessThanOrEqualTo(844 - 320));
          expect(
            tester.getBottomRight(find.text('Save note')).dy,
            lessThanOrEqualTo(844 - 320),
          );
          expect(tester.takeException(), isNull);
          await tester.tap(find.byTooltip('Hide keyboard'));
          tester.view.resetViewInsets();
          await tester.pumpAndSettle();
          expect(find.text('Current thought'), findsOneWidget);
          await tester.tap(find.text('Current thought'));
          await tester.pumpAndSettle();
          expect(editor().document.toPlainText(), 'Current thought\n');
          expect(find.text('Update note'), findsOneWidget);
          expect(find.text('See reference'), findsOneWidget);
          editor().replaceText(
            0,
            editor().document.length - 1,
            'Updated thought',
            const TextSelection.collapsed(offset: 15),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text('Update note'));
          await tester.pumpAndSettle();
          expect(store.notes.length, 3);
          expect(store.notes.first['body'], 'Updated thought');
          expect(store.notes.first['version'], 2);
          expect(store.notes.first['metadata_json'], originalReference);
          expect(store.notes.last['body'], 'Distant thought');
          await tester.tap(find.byTooltip('Close editor'));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Text note'));
          await tester.pumpAndSettle();
          expect(editor().document.toPlainText(), 'Unfinished new note\n');
          expect(find.text('Save note'), findsOneWidget);
          expect(find.text('See reference'), findsNothing);
          await tester.tap(find.byTooltip('Close editor'));
          await tester.pumpAndSettle();
          tester.widget<Slider>(find.byType(Slider)).onChanged!(29);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Text note'));
          await tester.pumpAndSettle();
          expect(
            find.descendant(of: drawer, matching: find.text('Distant thought')),
            findsOneWidget,
          );
          expect(
            find.descendant(of: drawer, matching: find.text('Updated thought')),
            findsNothing,
          );
          expect(editor().document.toPlainText(), '\n');
          await tester.tap(find.byTooltip('Close editor'));
          await tester.pumpAndSettle();
          tester.widget<Slider>(find.byType(Slider)).onChanged!(15);
          await tester.pumpAndSettle();
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Text note'));
          await tester.pumpAndSettle();
          expect(find.text('No notes at this position.'), findsOneWidget);
          expect(find.text('Save note'), findsOneWidget);
          expect(requests, 0);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        },
      );
    }
  }
}
