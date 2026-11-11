import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/reader_text.dart';
import 'package:mobile/widgets/speed_reader.dart';
import 'package:mobile/widgets/paged_reader.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

void main() {
  testWidgets('empty speed reader disables playback on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpeedReader(
            passages: const [
              {'id': 'empty', 'text': ' \r\n '},
            ],
            display: (p) => ReaderText(p['text'] as String),
            textSize: 27,
            wordsPerMinute: 300,
            onSpeed: (_) {},
            onPosition: (_, _) {},
          ),
        ),
      ),
    );
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Start speed reading',
            ),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('No extracted text available.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('saved rate is bounded and opening settings pauses playback', (
    tester,
  ) async {
    final doc = <String, dynamic>{
      'id': -1,
      'type': 'text',
      'title': 'Source',
      'passages': [
        {'id': 'one', 'text': 'Alpha beta gamma delta'},
      ],
    };
    final store = ReaderStore(
      doc,
      preferences: {'reader_mode': 'speed', 'reader_speed_wpm': '99999'},
    );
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
    expect(
      tester.widget<SpeedReader>(find.byType(SpeedReader)).wordsPerMinute,
      1000,
    );
    await tester.tap(find.byTooltip('Start speed reading'));
    await tester.pump();
    await tester.tap(find.byTooltip('Reading settings'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pause speed reading'), findsNothing);
    expect(find.byTooltip('Start speed reading'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  test('tokens retain literal Unicode text and display offsets', () {
    const text = '  Ciao 😀\r\n  mondo!\télève';
    final words = SpeedWord.tokenize(text);
    expect(words.map((w) => w.text), ['Ciao', '😀', 'mondo!', 'élève']);
    for (final word in words) {
      expect(text.substring(word.start, word.end), word.text);
    }
    expect(SpeedWord.tokenize(' \r\n\t'), isEmpty);
  });

  testWidgets(
    'explicit playback, punctuation, empty sections, finish and lifecycle pause',
    (tester) async {
      final key = GlobalKey<SpeedReaderState>();
      final positions = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpeedReader(
              key: key,
              passages: const [
                {'id': 'a', 'text': 'One two.'},
                {'id': 'blank', 'text': ' \n '},
                {'id': 'b', 'text': 'Three'},
              ],
              display: (p) => ReaderText(p['text'] as String),
              textSize: 19,
              wordsPerMinute: 300,
              onSpeed: (_) {},
              onPosition: (id, fraction) => positions.add(id),
            ),
          ),
        ),
      );
      String word() =>
          tester.widget<Text>(find.byKey(const ValueKey('speed-word'))).data!;
      await tester.pump(const Duration(seconds: 1));
      expect(word(), 'One');
      await tester.tap(find.byTooltip('Start speed reading'));
      await tester.pump(const Duration(milliseconds: 201));
      expect(word(), 'two.');
      await tester.pump(const Duration(milliseconds: 210));
      expect(word(), 'two.');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      expect(word(), 'two.');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byTooltip('Start speed reading'), findsOneWidget);
      await tester.tap(find.byTooltip('Start speed reading'));
      await tester.pump(const Duration(milliseconds: 321));
      expect(word(), 'Three');
      expect(positions.last, 'b');
      await tester.pump(const Duration(milliseconds: 201));
      expect(find.byTooltip('Start speed reading'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous word'));
      await tester.pump();
      expect(word(), 'two.');
      key.currentState!.jumpToPassage('a', fraction: .5);
      await tester.pump();
      expect(word(), 'two.');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'reader persists speed mode, speed and checkpoint across mode changes and reopen',
    (tester) async {
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Source',
        'open_passage_id': 'two',
        'passages': [
          {'id': 'one', 'text': 'Beginning'},
          {'id': 'two', 'text': 'Alpha beta gamma delta'},
        ],
      };
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No network');
        }),
      );
      addTearDown(api.client.close);
      final store = ReaderStore(doc);
      final repo = ReaderRepository(api, store);
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(document: doc, repo: repo),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> mode(String label) async {
        await tester.tap(find.byTooltip('Reading settings'));
        await tester.pumpAndSettle();
        final tile = find.widgetWithText(RadioListTile<String>, label);
        await tester.ensureVisible(tile);
        await tester.tap(tile);
        await tester.pumpAndSettle();
      }

      await open();
      await mode('Speed reading');
      expect(store.metadata['reader_mode'], 'speed');
      expect(find.byType(SpeedReader), findsOneWidget);
      tester
          .state<SpeedReaderState>(find.byType(SpeedReader))
          .jumpToPassage('two');
      await tester.pump();
      await tester.tap(find.byTooltip('Next word'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(store.savedPosition?['passage_id'], 'two');
      expect(store.savedPosition?['fraction'], greaterThan(0));
      final speed = tester.widget<SpeedReader>(find.byType(SpeedReader));
      speed.onSpeed(450);
      await tester.pumpAndSettle();
      expect(store.metadata['reader_speed_wpm'], '450');
      await mode('Page turning');
      expect(find.byType(PagedReader), findsOneWidget);
      await mode('Speed reading');
      await mode('Vertical scrolling');
      expect(find.byType(SpeedReader), findsNothing);
      await mode('Speed reading');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      doc.remove('open_passage_id');
      await open();
      expect(
        tester.widget<SpeedReader>(find.byType(SpeedReader)).wordsPerMinute,
        450,
      );
      expect(find.byTooltip('Start speed reading'), findsOneWidget);
      expect(doc['passages'][1]['text'], 'Alpha beta gamma delta');
      expect(store.notes, isEmpty);
      expect(requests, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
