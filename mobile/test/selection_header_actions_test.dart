import 'package:flutter/material.dart';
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
  Future<void> highlight(
    int documentId,
    String text,
    Map<String, dynamic> locator,
  ) async {
    final marks = (store as SelectionStore).highlights;
    if (marks.isNotEmpty) {
      marks.clear();
    } else {
      marks.add({
        'document_id': documentId,
        'selected_text': text,
        'locator_json': Map<String, dynamic>.from(locator),
      });
    }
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
        await select();
        expect(header('Export document'), findsNothing);
        expect(header('Reading settings'), findsNothing);
        expect(header('Highlight'), findsOneWidget);
        expect(header('Add note'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(Icons.mic_none_outlined),
          ),
          findsOneWidget,
        );
        await tester.tap(header('Highlight'));
        await tester.pumpAndSettle();
        expect(store.highlights.single['selected_text'], 'First sentence');
        expect(store.highlights.single['locator_json'], {
          'passage_id': 'p0',
          'start': 2,
          'end': 16,
          'content_hash': 'original',
        });
        expect(header('Remove highlight'), findsOneWidget);
        await tester.tap(header('Remove highlight'));
        await tester.pumpAndSettle();
        expect(store.highlights, isEmpty);

        await select(collapsed: true);
        expect(header('Export document'), findsOneWidget);
        expect(header('Highlight'), findsNothing);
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
