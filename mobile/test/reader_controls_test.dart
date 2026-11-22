import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/speech_player.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/app_appearance.dart';
import 'package:mobile/main.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

class _Store extends ReaderStore {
  _Store(super.document);
  @override
  Future<List<Map<String, dynamic>>> all(String entity) async =>
      entity == 'highlights'
      ? [
          {
            'id': -5,
            'document_id': -1,
            'selected_text': 'Marked text',
            'locator_json': {'passage_id': 'one', 'start': 0, 'end': 6},
          },
        ]
      : super.all(entity);
}

class _Speech implements SpeechTransport {
  @override
  Stream<Map<String, dynamic>> get events => const Stream.empty();
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? args]) async =>
      method == 'voices' || method == 'dictationLanguages' ? [] : null;
}

// Voice discovery may keep animating when no native inventory is supplied.
Future<void> settleAudioControls(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
}

void main() {
  testWidgets(
    'narrow reader has back and three nonoverlapping toolbar actions',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'A long source title',
        'passages': [
          {'id': 'one', 'text': 'Source text'},
        ],
      };
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SourceReader(
                      document: doc,
                      repo: ReaderRepository(api, ReaderStore(doc)),
                      speechTransport: _Speech(),
                    ),
                  ),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final back = tester.getRect(find.byTooltip('Back'));
      final download = tester.getRect(find.byTooltip('Share document'));
      final listen = tester.getRect(find.byIcon(Icons.headphones_outlined));
      final settings = tester.getRect(find.byTooltip('Reading settings'));
      expect(back.right, lessThanOrEqualTo(download.left));
      expect(download.right, lessThanOrEqualTo(listen.left));
      expect(listen.right, lessThanOrEqualTo(settings.left));
      expect(settings.right, lessThanOrEqualTo(320));
      expect(find.byTooltip('Find in text'), findsNothing);
      await tester.tap(find.byTooltip('Reading settings'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'reader settings');
      expect(find.text('Dark theme'), findsOneWidget);
      expect(find.text('Page turning'), findsOneWidget);
      expect(find.text('Audio settings'), findsOneWidget);
      await tester.ensureVisible(find.text('Audio settings'));
      await tester.tap(find.text('Audio settings'));
      await settleAudioControls(tester);
      expect(find.byType(SpeechPlayer), findsOneWidget);
      expect(find.text('Audio settings'), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'audio settings');
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'dark highlight cards retain readable text and local export can cancel',
    (tester) async {
      final oldTheme = appAppearance.value;
      appAppearance.value = ThemeMode.dark;
      addTearDown(() => appAppearance.value = oldTheme);
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Source',
        'passages': [
          {'id': 'one', 'text': 'Marked text'},
        ],
      };
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend traffic')),
      );
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: workspaceTheme(Brightness.dark),
          home: SourceReader(
            document: doc,
            repo: ReaderRepository(api, _Store(doc)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = find.text('Highlighted: Marked text');
      expect(text, findsOneWidget);
      final background = tester
          .widget<Container>(
            find.ancestor(of: text, matching: find.byType(Container)).first,
          )
          .color!;
      final foreground = DefaultTextStyle.of(tester.element(text)).style.color!;
      final contrast =
          (foreground.computeLuminance() + .05) /
          (background.computeLuminance() + .05);
      expect(contrast, greaterThan(4.5));
      await tester.tap(find.byTooltip('Share document'));
      await tester.pumpAndSettle();
      expect(find.text('Share document'), findsOneWidget);
      await tester.tap(find.text('Download document'));
      await tester.pumpAndSettle();
      expect(find.text('Include references and highlights'), findsOneWidget);
      expect(find.text('Include source text'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Include references and highlights'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'headphones use current reader passage rather than source beginning',
    (tester) async {
      final doc = <String, dynamic>{
        'id': -1,
        'type': 'text',
        'title': 'Source',
        'open_passage_id': 'two',
        'passages': [
          {'id': 'one', 'text': 'Beginning. ' * 400},
          {'id': 'two', 'text': 'Current section'},
          {'id': 'three', 'text': 'Following section. ' * 400},
        ],
      };
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend traffic')),
      );
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: doc,
            speechTransport: _Speech(),
            repo: ReaderRepository(api, ReaderStore(doc)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.headphones_outlined));
      await settleAudioControls(tester);
      expect(
        tester.widget<SpeechPlayer>(find.byType(SpeechPlayer)).startPassage,
        'two',
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}
