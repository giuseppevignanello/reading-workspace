import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/guided_reader.dart';
import 'package:mobile/widgets/reader_annotations.dart';
import 'package:mobile/widgets/reader_text.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

TextPainter painterFor(String text, double width) => TextPainter(
  text: TextSpan(text: text, style: const TextStyle(fontSize: 19)),
  textDirection: TextDirection.ltr,
)..layout(maxWidth: width);

Widget guidedText(
  Map<String, dynamic> p,
  ReaderText display,
  SourceTextRange range,
) => ReaderAnnotations(
  selectable: SelectableText(
    display.text,
    style: const TextStyle(fontSize: 19),
  ),
  annotations: const [],
  focusRange: range,
  onOpenNote: (_) {},
);

SourceTextRange focus(WidgetTester tester) => tester
    .widget<ReaderAnnotations>(find.byType(ReaderAnnotations))
    .focusRange!;
String focusText(WidgetTester tester) {
  final annotation = tester.widget<ReaderAnnotations>(
    find.byType(ReaderAnnotations),
  );
  final r = annotation.focusRange!;
  return annotation.selectable.data!.substring(r.start, r.end);
}

void main() {
  testWidgets('guided search pauses and jumps to the matching sentence', (
    tester,
  ) async {
    final doc = <String, dynamic>{
      'id': -1,
      'type': 'text',
      'title': 'Source',
      'passages': [
        {'id': 'one', 'text': 'First sentence. More words.'},
        {
          'id': 'two',
          'text': 'Earlier sentence. Unique target sentence. Last sentence.',
        },
      ],
    };
    final api = WorkspaceApi(
      client: MockClient((_) async => throw StateError('No backend')),
    );
    addTearDown(api.client.close);
    final store = ReaderStore(doc, preferences: {'reader_mode': 'guided'});
    await tester.pumpWidget(
      MaterialApp(
        home: SourceReader(document: doc, repo: ReaderRepository(api, store)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Start guided reading'));
    await tester.tap(find.byTooltip('Reading settings'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pause guided reading'), findsNothing);
    await tester.ensureVisible(find.text('Find in text'));
    await tester.tap(find.text('Find in text'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Unique target');
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(focusText(tester), 'Unique target sentence.');
    expect(find.byTooltip('Start guided reading'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    expect(store.savedPosition?['passage_id'], 'two');
    expect(store.notes, isEmpty);
    expect(store.progress, isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });

  testWidgets('empty guided content disables playback on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GuidedReader(
            passages: const [],
            display: (p) => ReaderText(p['text'] as String),
            style: (_) => const TextStyle(fontSize: 19),
            textBuilder: guidedText,
            lines: true,
            wordsPerMinute: 300,
            onLines: (_) {},
            onSpeed: (_) {},
            onPlay: () {},
            onPosition: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(
            find.byWidgetPredicate(
              (w) => w is IconButton && w.tooltip == 'Start guided reading',
            ),
          )
          .onPressed,
      isNull,
    );
    expect(find.text('No extracted text available.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('sentence groups preserve Unicode, decimals and raw source mapping', () {
    final display = ReaderText(
      '  Il sig. Rossi paga 3.14 euro. 😀 Tutto bene!\r\nFine.',
    );
    final painter = painterFor(display.text, 300);
    addTearDown(painter.dispose);
    final ranges = guidedRanges(display, lines: false, painter: painter);
    expect(ranges.map((r) => display.text.substring(r.start, r.end)), [
      'Il sig. Rossi paga 3.14 euro.',
      '😀 Tutto bene!',
      'Fine.',
    ]);
    for (final range in ranges) {
      final source = display.selection(range.start, range.end)!;
      expect(
        String.fromCharCodes(
          display.source.runes
              .skip(source.start)
              .take(source.end - source.start),
        ),
        source.quote,
      );
    }
  });

  test('visual line ranges follow wrapping width and skip empty lines', () {
    final display = ReaderText(
      'Alpha beta gamma delta epsilon zeta eta theta.\n\n😀 Next line.',
    );
    final narrow = painterFor(display.text, 100),
        wide = painterFor(display.text, 600);
    addTearDown(narrow.dispose);
    addTearDown(wide.dispose);
    final lines = guidedRanges(display, lines: true, painter: narrow);
    expect(
      lines.length,
      greaterThan(guidedRanges(display, lines: true, painter: wide).length),
    );
    expect(
      lines
          .map((r) => display.text.substring(r.start, r.end))
          .join(' ')
          .replaceAll(RegExp(r'\s+'), ''),
      display.text.replaceAll(RegExp(r'\s+'), ''),
    );
    for (final r in lines) {
      expect(display.selection(r.start, r.end), isNotNull);
    }
  });

  for (final dark in [false, true]) {
    testWidgets(
      'blue focus is transient and saved yellow highlight returns, dark=$dark',
      (tester) async {
        Widget content(SourceTextRange? range) => MaterialApp(
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          home: Scaffold(
            body: ReaderAnnotations(
              selectable: const SelectableText('Alpha beta'),
              annotations: const [ReaderAnnotation(0, 5)],
              focusRange: range,
              onOpenNote: (_) {},
            ),
          ),
        );
        TextSpan span() => tester
            .widget<SelectableText>(find.byType(SelectableText))
            .textSpan!;
        await tester.pumpWidget(content((start: 0, end: 5)));
        expect(
          (span().children!.first as TextSpan).style!.backgroundColor,
          dark ? ReaderAnnotations.focusDark : ReaderAnnotations.focusLight,
        );
        expect(span().toPlainText(), 'Alpha beta');
        await tester.pumpWidget(content((start: 6, end: 10)));
        expect(
          (span().children!.first as TextSpan).style!.backgroundColor,
          const Color(0xffffd966),
        );
        expect(span().toPlainText(), 'Alpha beta');
      },
    );
  }

  testWidgets(
    'word-based timing crosses blank sections and pauses at end and in background',
    (tester) async {
      final positions = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GuidedReader(
              passages: const [
                {'id': 'a', 'text': 'Alpha beta. Gamma delta.'},
                {'id': 'blank', 'text': ' \n '},
                {'id': 'b', 'text': 'Final words.'},
              ],
              display: (p) => ReaderText(p['text'] as String),
              style: (_) => const TextStyle(fontSize: 19),
              textBuilder: guidedText,
              lines: false,
              wordsPerMinute: 300,
              onLines: (_) {},
              onSpeed: (_) {},
              onPlay: () {},
              onPosition: (id, fraction) => positions.add(id),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(focusText(tester), 'Alpha beta.');
      await tester.pump(const Duration(seconds: 1));
      expect(focusText(tester), 'Alpha beta.');
      await tester.tap(find.byTooltip('Start guided reading'));
      await tester.pump(const Duration(milliseconds: 399));
      expect(focusText(tester), 'Alpha beta.');
      await tester.pump(const Duration(milliseconds: 2));
      expect(focusText(tester), 'Gamma delta.');
      await tester.pump(const Duration(milliseconds: 401));
      await tester.pump();
      expect(focusText(tester), 'Final words.');
      expect(positions.last, 'b');
      // Playback must continue through a section change, then stop at document end.
      expect(find.byTooltip('Pause guided reading'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 401));
      expect(find.byTooltip('Start guided reading'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous guided segment'));
      await tester.pumpAndSettle();
      expect(focusText(tester), 'Gamma delta.');
      await tester.tap(find.byTooltip('Start guided reading'));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 2));
      expect(focusText(tester), 'Gamma delta.');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byTooltip('Start guided reading'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('line mode follows a distant position and remeasures on resize', (
    tester,
  ) async {
    final key = GlobalKey<GuidedReaderState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GuidedReader(
            key: key,
            passages: [
              {'id': 'long', 'text': 'Alpha beta gamma delta epsilon. ' * 100},
            ],
            display: (p) => ReaderText(p['text'] as String),
            style: (_) => const TextStyle(fontSize: 19),
            textBuilder: guidedText,
            lines: true,
            wordsPerMinute: 300,
            onLines: (_) {},
            onSpeed: (_) {},
            onPlay: () {},
            onPosition: (_, _) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    key.currentState!.jumpToPassage('long', fraction: .8);
    await tester.pumpAndSettle();
    final old = focus(tester).start;
    expect(old, greaterThan(2000));
    final scroll = tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scroll.position.pixels, greaterThan(0));
    await tester.tap(find.byTooltip('Start guided reading'));
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Start guided reading'), findsOneWidget);
    expect((focus(tester).start - old).abs(), lessThan(100));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'reader persists guided options, preserves notes and restores without transport',
    (tester) async {
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Source',
        'passages': [
          {'id': 'one', 'text': 'Alpha beta. Gamma delta. Final sentence.'},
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
      final store = ReaderStore(doc);
      final note = <String, dynamic>{
        'id': -10,
        'document_id': -1,
        'body': 'Preserve me',
        'metadata_json': {
          'source_reference': {
            'locator_json': {'passage_id': 'one', 'start': 0, 'end': 5},
          },
        },
      };
      store.notes.add(note);
      final repo = ReaderRepository(api, store);
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(document: doc, repo: repo),
          ),
        );
        await tester.pumpAndSettle();
      }

      await open();
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      final tile = find.widgetWithText(RadioListTile<String>, 'Guided reading');
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(store.metadata['reader_mode'], 'guided');
      tester
          .state<GuidedReaderState>(find.byType(GuidedReader))
          .jumpToPassage('one');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Next guided segment'));
      await tester.pump(const Duration(milliseconds: 700));
      expect(store.savedPosition!['fraction'], greaterThan(0));
      expect(focusText(tester), 'Gamma delta.');
      var reader = tester.widget<GuidedReader>(find.byType(GuidedReader));
      reader.onSpeed(450);
      reader.onLines(true);
      await tester.pumpAndSettle();
      expect(store.metadata['reader_guided_wpm'], '450');
      expect(store.metadata['reader_guided_unit'], 'lines');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await open();
      reader = tester.widget<GuidedReader>(find.byType(GuidedReader));
      expect(reader.wordsPerMinute, 450);
      expect(reader.lines, isTrue);
      expect(find.byTooltip('Start guided reading'), findsOneWidget);
      expect(store.notes.single, note);
      expect(
        doc['passages'][0]['text'],
        'Alpha beta. Gamma delta. Final sentence.',
      );
      expect(requests, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
