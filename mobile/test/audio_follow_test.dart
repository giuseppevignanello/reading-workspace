import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/speech_player.dart';
import 'package:mobile/audio/speech_text.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/reader_text.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

// These navigation tests do not provide a native voice inventory. Let reader
// transitions finish while the discovery status may continue animating.
Future<void> settleReader(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
}

void main() {
  for (final pages in [false, true]) {
    testWidgets('audio follows sentences within a long passage, pages=$pages', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(430, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final body = '😀 A sentence for listening. ' * 160;
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Listening source',
        'passages': [
          {'id': 'long', 'type': 'p', 'text': body},
          for (var i = 0; i < 60; i++)
            {'id': 'p$i', 'type': 'p', 'text': 'Distant passage $i.'},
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
        doc,
        preferences: {'reader_mode': pages ? 'pages' : 'scroll'},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(document: doc, repo: ReaderRepository(api, store)),
        ),
      );
      await settleReader(tester);
      await tester.tap(find.byTooltip('Listen offline'));
      await settleReader(tester);
      final player = tester.widget<SpeechPlayer>(find.byType(SpeechPlayer));
      expect(
        tester.state<SpeechPlayerState>(find.byType(SpeechPlayer)).follow,
        isTrue,
      );
      final chunks = speechChunks('long', ReaderText(body));
      for (final index in [0, 70, 100, 3]) {
        final chunk = chunks[index];
        player.onSpoken(chunk);
        player.onFollow(chunk);
        await settleReader(tester);
        final text = find.byWidgetPredicate(
          (w) =>
              w is SelectableText &&
              (w.textSpan?.toPlainText() ?? w.data ?? '').contains(
                'A sentence',
              ),
        );
        final editable = tester.state<EditableTextState>(
          find.descendant(of: text.first, matching: find.byType(EditableText)),
        );
        final shown = editable.widget.controller.text;
        // All sentence text repeats; page mode renders the selected fragment.
        final offset = pages ? shown.indexOf('😀') : chunk.displayStart;
        final caret = editable.renderEditable.getLocalRectForCaret(
          TextPosition(offset: offset),
        );
        final position = editable.renderEditable.localToGlobal(caret.center);
        expect(position.dy, greaterThan(50));
        expect(position.dy, lessThan(700));
      }
      final distant = speechChunks(
        'p59',
        ReaderText('Distant passage 59.'),
      ).first;
      player.onSpoken(distant);
      player.onFollow(distant);
      await settleReader(tester);
      expect(
        find.textContaining('Distant passage 59.', findRichText: true),
        findsWidgets,
      );
      expect(tester.takeException(), isNull);
      expect(doc['passages'][0]['text'], body);
      expect(store.notes, isEmpty);
      expect(store.progress, isNull);
      expect(requests, 0);
      await tester.pumpWidget(const SizedBox());
      await settleReader(tester);
    });
  }
}
