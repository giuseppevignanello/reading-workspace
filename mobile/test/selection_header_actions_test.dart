import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:mobile/data/highlight_color.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/dictation_dialog.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';

import 'local_speech_test.dart' show FakeSpeech;
import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

class SelectionStore extends ReaderStore {
  SelectionStore(super.document, {super.preferences});
  final highlights = <Map<String, dynamic>>[];
  @override
  Future<List<Map<String, dynamic>>> all(String entity) async =>
      entity == 'highlights' ? highlights.toList() : super.all(entity);
}

class SelectionRepository extends ReaderRepository {
  SelectionRepository(super.api, SelectionStore super.store);
  @override
  Future<void> saveHighlight(
    int documentId,
    String text,
    Map<String, dynamic> locator,
  ) async {
    final marks = (store as SelectionStore).highlights;
    marks.add({
      'id': -marks.length - 1,
      'document_id': documentId,
      'selected_text': text,
      'locator_json': Map<String, dynamic>.from(locator),
      'color': HighlightColor.parse(
        await store.meta(HighlightColor.preferenceKey),
      ).name,
    });
  }

  @override
  Future<void> setHighlightColor(
    int documentId,
    List<int> ids,
    HighlightColor color,
  ) async {
    await store.setMeta(HighlightColor.preferenceKey, color.name);
    for (final h in (store as SelectionStore).highlights.where(
      (h) => ids.contains(h['id']),
    )) {
      h['color'] = color.name;
    }
  }

  @override
  Future<void> removeHighlights(int documentId, List<int> ids) async {
    (store as SelectionStore).highlights.removeWhere(
      (h) => ids.contains(h['id']),
    );
  }
}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    for (final mode in ['scroll', 'pages', 'guided']) {
      testWidgets('selection header actions: $platform $mode', (tester) async {
        FlutterSecureStorage.setMockInitialValues({'audio_language': 'en-US'});
        await tester.binding.setSurfaceSize(const Size(320, 850));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const raw = '😀 First sentence. Second sentence.';
        final doc = <String, dynamic>{
          'id': -1,
          'title': 'Source',
          'type': 'text',
          'content_hash': 'original',
          'passages': [
            {'id': 'p0', 'type': 'p', 'text': raw},
          ],
        };
        final store = SelectionStore(doc, preferences: {'reader_mode': mode});
        var requests = 0;
        final api = WorkspaceApi(
          client: MockClient((_) async {
            requests++;
            throw StateError('No transport');
          }),
        );
        final speech = FakeSpeech();
        addTearDown(api.client.close);
        addTearDown(speech.controller.close);
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(
              document: doc,
              repo: SelectionRepository(api, store),
              speechTransport: speech,
            ),
          ),
        );
        await tester.pumpAndSettle();
        Finder header(String tooltip) => find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip(tooltip),
        );
        Future<void> select({bool collapsed = false}) async {
          final text = find.byType(SelectableText).hitTestable().first;
          final state = tester.state<EditableTextState>(
            find.descendant(of: text, matching: find.byType(EditableText)),
          );
          state.widget.focusNode.requestFocus();
          await tester.pump();
          state.userUpdateTextEditingValue(
            TextEditingValue(
              text: raw,
              selection: TextSelection(
                baseOffset: 3,
                extentOffset: collapsed ? 3 : 17,
              ),
            ),
            SelectionChangedCause.longPress,
          );
          await tester.pump();
        }

        expect(header('Export document'), findsOneWidget);
        // Exercise real native long-press/drag recognizers, without replacing them.
        final editable = tester.state<EditableTextState>(
          find.byType(EditableText).first,
        );
        Offset caret(int offset) => editable.renderEditable.localToGlobal(
          editable.renderEditable
              .getLocalRectForCaret(TextPosition(offset: offset))
              .center,
        );
        final gesture = await tester.startGesture(caret(5));
        await tester.pump(
          kLongPressTimeout + const Duration(milliseconds: 100),
        );
        await gesture.moveTo(caret(16));
        await tester.pump();
        final nativeSelection = editable.textEditingValue.selection;
        expect(nativeSelection.isCollapsed, isFalse);
        expect(
          store.highlights,
          isEmpty,
          reason: 'No persistence before release',
        );
        await gesture.up();
        await tester.pumpAndSettle();
        expect(
          store.highlights,
          isEmpty,
          reason: 'Release only selects; saving requires an explicit click',
        );
        await tester.tap(header('Change highlight color'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Green'));
        await tester.pumpAndSettle();
        expect(
          store.highlights,
          isEmpty,
          reason: 'Choosing a color does not create a highlight',
        );
        expect(store.metadata[HighlightColor.preferenceKey], 'green');
        expect(header('Highlight'), findsOneWidget);
        expect(header('Remove highlight'), findsNothing);
        await tester.tap(header('Highlight'));
        await tester.pumpAndSettle();
        expect(store.highlights.length, 1);
        expect(
          editable.textEditingValue.selection,
          nativeSelection,
          reason:
              'Header updates and explicit saves must preserve native handles',
        );
        expect(
          store.highlights.single['selected_text'],
          raw.substring(nativeSelection.start, nativeSelection.end),
        );
        expect(header('Export document'), findsNothing);
        expect(header('Reading settings'), findsOneWidget);
        expect(tester.getCenter(header('Reading settings')).dx,
            greaterThan(tester.getCenter(header('Copy')).dx));
        expect(header('Copy'), findsOneWidget);
        expect(header('Add note'), findsOneWidget);
        expect(header('Change highlight color'), findsOneWidget);
        expect(header('Remove highlight'), findsOneWidget);
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = call.arguments['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.tap(header('Copy'));
        await tester.pump();
        expect(copied, store.highlights.single['selected_text']);
        await tester.tap(header('Change highlight color'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Pink'));
        await tester.pumpAndSettle();
        expect(store.highlights.single['color'], 'pink');
        expect(store.metadata[HighlightColor.preferenceKey], 'pink');
        await select(collapsed: true);
        await tester.pumpAndSettle();
        final painted = tester.widget<SelectableText>(
          find.byType(SelectableText).hitTestable().first,
        );
        expect(painted.textSpan, isNotNull);
        expect(
          painted.textSpan!.children!.whereType<TextSpan>().any(
            (span) =>
                span.style?.backgroundColor ==
                (mode == 'guided'
                    ? const Color(0xffb3e5fc)
                    : const Color(0xffffb8d2)),
          ),
          isTrue,
        );
        // Reselect a saved rich span with the real native gesture. It must not
        // disappear, change color or create a second record on release.
        final richEditable = tester.state<EditableTextState>(
          find.byType(EditableText).first,
        );
        Offset richCaret(int offset) =>
            richEditable.renderEditable.localToGlobal(
              richEditable.renderEditable
                  .getLocalRectForCaret(TextPosition(offset: offset))
                  .center,
            );
        final reselect = await tester.startGesture(richCaret(6));
        await tester.pump(
          kLongPressTimeout + const Duration(milliseconds: 100),
        );
        await reselect.moveTo(richCaret(14));
        await tester.pump();
        final richSelection = richEditable.textEditingValue.selection;
        expect(richSelection.isCollapsed, isFalse);
        await reselect.up();
        await tester.pumpAndSettle();
        expect(richEditable.textEditingValue.selection, richSelection);
        expect(store.highlights.length, 1);
        expect(store.highlights.single['color'], 'pink');
        await select();
        expect(header('Remove highlight'), findsOneWidget);
        await tester.tap(header('Remove highlight'));
        await tester.pumpAndSettle();
        expect(store.highlights, isEmpty);

        await select(collapsed: true);
        expect(header('Export document'), findsOneWidget);
        expect(header('Copy'), findsNothing);
        await select();
        await tester.tap(header('Add note'));
        await tester.pumpAndSettle();
        final editor = tester
            .widget<q.QuillEditor>(find.byType(q.QuillEditor))
            .controller;
        editor.replaceText(
          0,
          0,
          'Thought',
          const TextSelection.collapsed(offset: 7),
        );
        await tester.pump();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();
        final reference =
            store.notes.single['metadata_json']['source_reference'];
        expect(reference['quoted_text'], 'First sentence');
        expect(reference['locator_json']['start'], 2);
        expect(reference['locator_json']['end'], 16);
        await tester.tap(find.byTooltip('Close editor'));
        await tester.pumpAndSettle();
        await select();
        await tester.tap(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.mic_none_outlined),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DictationDialog), findsOneWidget);
        expect(
          speech.calls.any((c) => c.$1 == 'dictate'),
          isTrue,
          reason: '${speech.calls}',
        );
        speech.controller.add({
          'type': 'transcript',
          'session': speech.session('dictate'),
          'text': 'Spoken thought',
          'final': true,
        });
        await tester.pumpAndSettle();
        await tester.tap(find.text('Accept'));
        await tester.pumpAndSettle();
        final dictatedReference =
            store.notes.last['metadata_json']['source_reference'];
        expect(store.notes.length, 2);
        expect(
          store.highlights,
          isEmpty,
          reason: 'Written/dictated notes do not create highlights',
        );
        expect(dictatedReference['quoted_text'], 'First sentence');
        expect(dictatedReference['locator_json']['start'], 2);
        expect(dictatedReference['locator_json']['end'], 16);
        expect(doc['passages'][0]['text'], raw);
        expect(requests, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
      }, variant: TargetPlatformVariant({platform}));
    }
  }
}
