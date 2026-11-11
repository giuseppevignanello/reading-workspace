import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/l10n/app_language.dart';
import 'package:mobile/audio/speech_copy.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/audio/dictation_language.dart';
import 'package:mobile/audio/speech_player.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/widgets/note_editor.dart';
import 'package:mobile/widgets/reader_text.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Speech implements SpeechTransport {
  final stream = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final calls = <(String, Map<String, dynamic>?)>[];
  Completer<void>? voiceInventoryReady;
  String? voiceLocaleOverride;
  String? detectedLocale = 'en';
  List<Map<String, String>>? installedVoices;
  @override
  Stream<Map<String, dynamic>> get events => stream.stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? args]) async {
    calls.add((method, args));
    if (method == 'dictationAvailable') return true;
    if (method == 'detectLanguage') return detectedLocale;
    if (method == 'dictationLanguages') return <String>[];
    if (method == 'voices') {
      await voiceInventoryReady?.future;
      return installedVoices ??
          [
            {
              'id': 'offline',
              'name': 'Installed voice',
              'locale': voiceLocaleOverride ?? 'en-US',
            },
          ];
    }
    return null;
  }
}

// Preparation intentionally animates until a native event. Allow sheet/button
// animations to finish without waiting for the indeterminate spinner to stop.
Future<void> settlePlayer(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (!tester.binding.hasScheduledFrame) return;
  }
  if (find.byType(CircularProgressIndicator).evaluate().isEmpty) {
    await tester.pumpAndSettle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late LocalStore store;
  late WorkspaceRepository repo;
  late _Speech speech;
  late Map<String, dynamic> doc;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    repo = WorkspaceRepository(
      WorkspaceApi(
        client: MockClient((_) async {
          fail('Local audio must never contact the backend');
        }),
      ),
      store,
    );
    doc = await repo.importLocal(
      Uint8List.fromList(utf8.encode('😀 First sentence. Second sentence.')),
      'sample.txt',
    );
    speech = _Speech();
  });
  tearDown(() async {
    await speech.stream.close();
    await store.db.close();
  });
  for (final language in ['en', 'it', 'ca', 'es']) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'audio waits stay visible without covering reading: $language $brightness',
        (tester) async {
          tester.view.physicalSize = const Size(320, 740);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final previousLanguage = appLanguage.value;
          appLanguage.value = language;
          addTearDown(() => appLanguage.value = previousLanguage);
          final copy = SpeechCopy(language);
          final preferences = DictationLanguage(
            read: () async => 'en-US',
            write: (_) async {},
          );
          speech.voiceInventoryReady = Completer<void>();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                colorScheme: ColorScheme.fromSeed(
                  seedColor: Colors.indigo,
                  brightness: brightness,
                ),
              ),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.6)),
                child: child!,
              ),
              home: Scaffold(
                body: const SizedBox.expand(
                  child: SingleChildScrollView(
                    child: Text('Readable source text'),
                  ),
                ),
                bottomNavigationBar: SpeechPlayer(
                  repo: repo,
                  document: doc,
                  passages: (doc['passages'] as List)
                      .cast<Map<String, dynamic>>(),
                  preferences: preferences,
                  transport: speech,
                  display: (p) => ReaderText(p['text']),
                  onClose: () {},
                  onFollow: (_) {},
                  onSpoken: (_) {},
                ),
              ),
            ),
          );
          for (
            var i = 0;
            i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
            i++
          ) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 10)),
            );
            await tester.pump();
          }
          expect(speech.calls.any((c) => c.$1 == 'voices'), isTrue);
          final banner = find.byKey(const ValueKey('audio-waiting-status'));
          void checkWaiting(String message) {
            expect(find.text(message), findsOneWidget);
            expect(find.byType(CircularProgressIndicator), findsOneWidget);
            final reading = tester.getRect(find.byType(SingleChildScrollView));
            final status = tester.getRect(banner);
            expect(reading.height, greaterThan(400));
            expect(reading.bottom, lessThanOrEqualTo(status.top));
            expect(
              status.bottom,
              lessThanOrEqualTo(
                tester.getTopLeft(find.byTooltip(copy.text('stop'))).dy,
              ),
            );
            final decoration =
                tester.widget<Container>(banner).decoration! as BoxDecoration;
            final theme = Theme.of(tester.element(banner));
            expect(decoration.color, theme.colorScheme.primaryContainer);
            expect(decoration.color, isNot(theme.scaffoldBackgroundColor));
            expect(
              find.ancestor(
                of: banner,
                matching: find.byWidgetPredicate(
                  (w) => w is Semantics && w.properties.liveRegion == true,
                ),
              ),
              findsOneWidget,
            );
            expect(tester.takeException(), isNull);
          }

          checkWaiting(copy.text('loading'));
          await tester.pump(const Duration(seconds: 2));
          checkWaiting(copy.text('loading'));
          speech.voiceInventoryReady!.complete();
          await settlePlayer(tester);
          expect(banner, findsNothing);
          await tester.tap(find.byTooltip(copy.text('play')));
          await tester.pump();
          checkWaiting(copy.text('preparing_voice'));
          await tester.tap(find.byTooltip(copy.text('pause')));
          final session = speech.calls
              .lastWhere((c) => c.$1 == 'listen')
              .$2!['session'];
          speech.stream.add({'type': 'paused', 'session': session, 'index': 0});
          await settlePlayer(tester);
          expect(banner, findsNothing);
          expect(find.text('Readable source text'), findsOneWidget);
          await tester.pumpWidget(const SizedBox());
          preferences.dispose();
        },
      );
    }
  }

  testWidgets(
    'preparation remains visible until playback, pause, failure or stop',
    (tester) async {
      final preferences = DictationLanguage(
        read: () async => 'en-US',
        write: (_) async {},
      );
      final followed = <int>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SpeechPlayer(
              repo: repo,
              document: doc,
              passages: (doc['passages'] as List).cast<Map<String, dynamic>>(),
              preferences: preferences,
              transport: speech,
              display: (p) => ReaderText(p['text']),
              onClose: () {},
              onFollow: (chunk) => followed.add(chunk.source.start),
              onSpoken: (_) {},
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settlePlayer(tester);
      final message = find.text(
        'Preparing the voice… Playback will start shortly.',
      );
      expect(message, findsNothing);
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      final token = speech.calls
          .lastWhere((c) => c.$1 == 'listen')
          .$2!['session'];
      expect(message, findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      speech.stream.add({'type': 'playing', 'session': 'old', 'index': 0});
      await tester.pump();
      expect(message, findsOneWidget);
      expect(followed, isEmpty);
      for (final type in ['playing', 'paused', 'completed', 'error']) {
        speech.stream.add({'type': 'preparing', 'session': token, 'index': 1});
        await tester.pump();
        expect(message, findsOneWidget);
        speech.stream.add({'type': type, 'session': token, 'index': 1});
        await settlePlayer(tester);
        expect(message, findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
      final state = tester.state<SpeechPlayerState>(find.byType(SpeechPlayer));
      expect(followed, [state.audio!.chunks[1].source.start]);
      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      final newToken = speech.calls
          .lastWhere((c) => c.$1 == 'listen')
          .$2!['session'];
      final toggle = state
          .settings(state.context)
          .whereType<SwitchListTile>()
          .single;
      toggle.onChanged!(false);
      speech.stream.add({'type': 'playing', 'session': newToken, 'index': 0});
      await tester.pump();
      expect(followed, hasLength(1));
      // Re-enabling follow immediately reveals the active sentence.
      state
          .settings(state.context)
          .whereType<SwitchListTile>()
          .single
          .onChanged!(true);
      expect(followed.last, state.audio!.chunks[0].source.start);
      await tester.tap(find.byTooltip('Stop'));
      await settlePlayer(tester);
      expect(message, findsNothing);
      speech.stream.add({'type': 'preparing', 'session': token, 'index': 1});
      await settlePlayer(tester);
      expect(message, findsNothing);
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
    },
  );

  testWidgets(
    'minimal player cycles and persists speed, stops and totally closes',
    (tester) async {
      final preferences = DictationLanguage(
        read: () async => 'en-US',
        write: (_) async {},
      );
      var closed = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SpeechPlayer(
              repo: repo,
              document: doc,
              passages: (doc['passages'] as List).cast<Map<String, dynamic>>(),
              preferences: preferences,
              transport: speech,
              display: (p) => ReaderText(p['text']),
              onClose: () => closed = true,
              onFollow: (_) {},
              onSpoken: (_) {},
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settlePlayer(tester);
      expect(find.byType(Slider), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      await tester.tap(find.byTooltip('Play'));
      await settlePlayer(tester);
      var current = 1.0;
      for (final next in [1.25, 1.5, 1.75, 2.0, .75, 1.0]) {
        await tester.tap(find.text('${current.toStringAsFixed(2)}×'));
        await settlePlayer(tester);
        expect(find.text('${next.toStringAsFixed(2)}×'), findsOneWidget);
        expect(
          speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['rate'],
          next,
        );
        current = next;
      }
      await tester.runAsync(() async {
        for (var i = 0; i < 100; i++) {
          final raw = await store.meta('audio_preferences');
          if (raw != null && jsonDecode(raw)['rate'] == 1.0) break;
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      });
      expect(
        jsonDecode(
          (await tester.runAsync<String?>(
            () => store.meta('audio_preferences'),
          ))!,
        )['rate'],
        1.0,
      );
      await tester.tap(find.byTooltip('Stop'));
      await settlePlayer(tester);
      expect(speech.calls.any((c) => c.$1 == 'stop'), true);
      expect(closed, false);
      await tester.tap(find.byTooltip('Stop and close listening'));
      await settlePlayer(tester);
      expect(closed, true);
      await tester.pumpWidget(const SizedBox());
      await settlePlayer(tester);
      preferences.dispose();
    },
  );

  testWidgets('audio starts at current section and can choose any section', (
    tester,
  ) async {
    final passages = <Map<String, dynamic>>[
      {'id': 'one', 'text': 'First section.'},
      {'id': 'two', 'text': 'Second section.'},
      {'id': 'three', 'text': 'Third section.'},
    ];
    final preferences = DictationLanguage(
      read: () async => 'en-US',
      write: (_) async {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: SpeechPlayer(
            repo: repo,
            document: doc,
            passages: passages,
            startPassage: 'two',
            currentPassage: () => 'three',
            preferences: preferences,
            display: (p) => ReaderText(p['text']),
            transport: speech,
            onClose: () {},
            onFollow: (_) {},
            onSpoken: (_) {},
          ),
        ),
      ),
    );
    for (
      var i = 0;
      i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await settlePlayer(tester);
    await tester.tap(find.byTooltip('Play'));
    await settlePlayer(tester);
    expect(speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['index'], 1);
    final player = tester.state<SpeechPlayerState>(find.byType(SpeechPlayer));
    player.openSettings();
    await settlePlayer(tester);
    final dropdown = tester.widget<DropdownButtonFormField<String>>(
      find.byWidgetPredicate(
        (w) =>
            w is DropdownButtonFormField<String> &&
            w.decoration.labelText == 'Start from section',
      ),
    );
    dropdown.onChanged!('one');
    await settlePlayer(tester);
    await tester.tapAt(const Offset(5, 80));
    await settlePlayer(tester);
    await tester.tap(find.byTooltip('Play'));
    await settlePlayer(tester);
    expect(speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['index'], 0);
    player.openSettings();
    await settlePlayer(tester);
    await tester.ensureVisible(find.text('Use current reading section'));
    await tester.tap(find.text('Use current reading section'));
    await settlePlayer(tester);
    await tester.tapAt(const Offset(5, 80));
    await settlePlayer(tester);
    await tester.ensureVisible(find.byTooltip('Play'));
    await tester.tap(find.byTooltip('Play'));
    await settlePlayer(tester);
    expect(speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['index'], 2);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    preferences.dispose();
  });
  for (final detected in ['it', 'fr', null]) {
    testWidgets('Auto reading resolves installed voices safely: $detected', (
      tester,
    ) async {
      speech.detectedLocale = detected;
      speech.installedVoices = [
        {'id': 'google::en', 'name': 'English', 'locale': 'en-US'},
        {'id': 'samsung::it', 'name': 'Italian', 'locale': 'it-IT'},
        {'id': 'google::it', 'name': 'Italian alternate', 'locale': 'it-IT'},
        {'id': 'google::de', 'name': 'German', 'locale': 'de-DE'},
      ];
      final preferences = DictationLanguage(
        read: () async => null,
        write: (_) async {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SpeechPlayer(
              repo: repo,
              preferences: preferences,
              document: doc,
              passages: (doc['passages'] as List).cast<Map<String, dynamic>>(),
              display: (p) => ReaderText(p['text']),
              transport: speech,
              onClose: () {},
              onFollow: (_) {},
              onSpoken: (_) {},
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && !speech.calls.any((c) => c.$1 == 'detectLanguage');
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settlePlayer(tester);
      if (detected == 'it') {
        await tester.tap(find.byTooltip('Play'));
        await settlePlayer(tester);
        final listen = speech.calls.lastWhere((c) => c.$1 == 'listen').$2!;
        expect(listen['voice'], 'samsung::it');
        expect(listen['locale'], 'it-IT');
        speech.stream.add({
          'type': 'error',
          'session': listen['session'],
          'reason': 'playback_synthesis',
        });
        await settlePlayer(tester);
        expect(
          find.textContaining('The engine could not read this passage'),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Play'));
        await settlePlayer(tester);
        final retry = speech.calls.lastWhere((c) => c.$1 == 'listen').$2!;
        speech.stream.add({
          'type': 'playing',
          'session': retry['session'],
          'index': 0,
          'voice': 'google::it',
        });
        await settlePlayer(tester);
        tester
            .state<SpeechPlayerState>(find.byType(SpeechPlayer))
            .openSettings();
        await settlePlayer(tester);
        final field = find.byKey(const ValueKey('it:2:google::it'));
        expect(tester.state<FormFieldState<String>>(field).value, 'google::it');
        await tester.tapAt(const Offset(5, 80));
        await settlePlayer(tester);
        expect(
          find.textContaining('The engine could not read this passage'),
          findsNothing,
        );
      } else {
        expect(
          tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Play',
                ),
              )
              .onPressed,
          isNull,
        );
        expect(speech.calls.where((c) => c.$1 == 'listen'), isEmpty);
        expect(
          find.textContaining(
            detected == null
                ? 'Could not detect'
                : 'The speech engine did not expose an offline voice',
          ),
          findsOneWidget,
        );
      }
      await tester.runAsync(() => store.db.rawQuery('SELECT * FROM metadata'));
      // One new global manual choice immediately overrides Auto in this reader.
      final detections = speech.calls
          .where((c) => c.$1 == 'detectLanguage')
          .length;
      await preferences.choose('de-DE');
      await settlePlayer(tester);
      await tester.tap(find.byTooltip('Play'));
      await settlePlayer(tester);
      expect(
        speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['locale'],
        'de-DE',
      );
      expect(
        speech.calls.where((c) => c.$1 == 'detectLanguage').length,
        detections,
      );
      expect(repo.api.backendEnabled, false);
      await tester.pumpWidget(const SizedBox());
      await settlePlayer(tester);
      preferences.dispose();
    });
  }
  testWidgets(
    'legacy workspace language migrates once to the global preference without changing source',
    (tester) async {
      await tester.runAsync(
        () => store.setMeta(
          'audio_preferences',
          jsonEncode({'version': 1, 'locale': 'it-IT', 'rate': 1.25}),
        ),
      );
      String? saved;
      final preferences = DictationLanguage(
        read: () async => null,
        write: (v) async {
          saved = v;
        },
      );
      speech.voiceLocaleOverride = 'it-IT';
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SpeechPlayer(
              repo: repo,
              preferences: preferences,
              document: doc,
              passages: (doc['passages'] as List).cast<Map<String, dynamic>>(),
              display: (p) => ReaderText(p['text']),
              transport: speech,
              onClose: () {},
              onFollow: (_) {},
              onSpoken: (_) {},
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settlePlayer(tester);
      expect(saved, 'it-IT');
      expect(speech.calls.where((c) => c.$1 == 'detectLanguage'), isEmpty);
      expect(
        (await tester.runAsync(
          () => store.get('documents', doc['id']),
        ))!['content_hash'],
        doc['content_hash'],
      );
      await tester.pumpWidget(const SizedBox());
      await settlePlayer(tester);
      preferences.dispose();
    },
  );
  testWidgets(
    'dictation confirms into rich editor only; explicit save retains canonical source',
    (tester) async {
      final text = TextEditingController(text: '**Existing** ');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteTextEditor(
              controller: text,
              label: 'Note',
              speechTransport: speech,
              beforeDictation: () async => repo.editable(),
            ),
          ),
        ),
      );
      await settlePlayer(tester);
      final rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.updateSelection(
        TextSelection.collapsed(offset: rich.document.length - 1),
        q.ChangeSource.local,
      );
      await tester.tap(find.byTooltip('Dictate note'));
      await settlePlayer(tester);
      await tester.tap(find.text('Start dictation'));
      await settlePlayer(tester);
      final session = speech.calls
          .lastWhere((c) => c.$1 == 'dictate')
          .$2!['session'];
      speech.stream.add({
        'type': 'transcript',
        'session': session,
        'text': '*literal* dictated words',
        'final': true,
      });
      await settlePlayer(tester);
      expect(text.text, '**Existing** ');
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      await tester.tap(find.text('Insert text'));
      await settlePlayer(tester);
      expect(
        rich.document.toPlainText(),
        'Existing *literal* dictated words\n',
      );
      expect(rich.document.toDelta().toJson().first['attributes'], {
        'bold': true,
      });
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      final passage = (doc['passages'] as List).first;
      final source = passage['text'] as String;
      final note = await tester.runAsync(
        () => repo.createNote(
          text.text,
          documentId: doc['id'],
          sourceReference: {
            'quoted_text': source,
            'locator_json': {
              'passage_id': passage['id'],
              'start': 0,
              'end': source.runes.length,
            },
          },
        ),
      );
      final saved = (await tester.runAsync(() => store.all('notes')))!.single;
      expect(saved['metadata_json']['note_key'], isNotEmpty);
      expect(saved['metadata_json']['source_reference']['quoted_text'], source);
      expect(saved['body'], note!['body']);
      expect(
        (await tester.runAsync(
          () => store.get('documents', doc['id']),
        ))!['content_hash'],
        doc['content_hash'],
      );
      expect(repo.api.backendEnabled, false);
      await tester.pumpWidget(const SizedBox());
      text.dispose();
    },
  );
  testWidgets(
    'migration guard prevents dictation without touching editor text',
    (tester) async {
      final text = TextEditingController(text: 'Unsaved text');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: NoteTextEditor(
              controller: text,
              label: 'Note',
              speechTransport: speech,
              beforeDictation: () async {
                throw StateError('Migration pending');
              },
            ),
          ),
        ),
      );
      await settlePlayer(tester);
      await tester.tap(find.byTooltip('Dictate note'));
      await settlePlayer(tester);
      expect(find.text('Start dictation'), findsNothing);
      expect(speech.calls, isEmpty);
      expect(text.text, 'Unsaved text');
      await tester.pumpWidget(const SizedBox());
      text.dispose();
    },
  );
  testWidgets(
    'listening stores only separate local position and preferences, no content writes',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final passages = (doc['passages'] as List).cast<Map<String, dynamic>>();
      final original = jsonEncode(
        await tester.runAsync<dynamic>(() => store.get('documents', doc['id'])),
      );
      const visual = '{"passage_id":"visual","fraction":0.7}';
      final uuid = (await tester.runAsync(
        () => store.identity('documents', doc['id']),
      ))!;
      await tester.runAsync(
        () => store.setMeta('reader_position:$uuid', visual),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SpeechPlayer(
              repo: repo,
              document: doc,
              passages: passages,
              display: (p) => ReaderText(p['text']),
              transport: speech,
              onClose: () {},
              onFollow: (_) {},
              onSpoken: (_) {},
            ),
          ),
        ),
      );
      for (
        var attempt = 0;
        attempt < 100 && !speech.calls.any((c) => c.$1 == 'voices');
        attempt++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settlePlayer(tester);
      await tester.tap(find.byTooltip('Play'));
      await settlePlayer(tester);
      final call = speech.calls.lastWhere((c) => c.$1 == 'listen').$2!;
      expect(call['chunks'], ['😀 First sentence.', 'Second sentence.']);
      speech.stream.add({
        'type': 'playing',
        'session': call['session'],
        'index': 1,
      });
      await settlePlayer(tester);
      final position = jsonDecode(
        (await tester.runAsync<dynamic>(
          () => store.meta('audio_position:$uuid'),
        ))!,
      );
      expect(position['start'], '😀 First sentence. '.runes.length);
      expect(
        await tester.runAsync<dynamic>(
          () => store.meta('reader_position:$uuid'),
        ),
        visual,
      );
      expect(
        jsonEncode(
          await tester.runAsync<dynamic>(
            () => store.get('documents', doc['id']),
          ),
        ),
        original,
      );
      expect(
        await tester.runAsync(() => store.all('reading_progress')),
        isEmpty,
      );
      expect(repo.api.backendEnabled, false);
      await tester.pumpWidget(const SizedBox());
      await settlePlayer(tester);
    },
  );
  for (final stale in [false, true]) {
    testWidgets('audio resume validates the source hash, stale=$stale', (
      tester,
    ) async {
      final uuid = (await tester.runAsync(
        () => store.identity('documents', doc['id']),
      ))!;
      final passage = (doc['passages'] as List).first;
      await tester.runAsync(
        () => store.setMeta(
          'audio_position:$uuid',
          jsonEncode({
            'version': 1,
            'content_hash': stale ? 'old-source' : doc['content_hash'],
            'passage_id': passage['id'],
            'start': '😀 First sentence. '.runes.length,
          }),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SpeechPlayer(
              repo: repo,
              document: doc,
              passages: (doc['passages'] as List).cast<Map<String, dynamic>>(),
              display: (p) => ReaderText(p['text']),
              transport: speech,
              onClose: () {},
              onFollow: (_) {},
              onSpoken: (_) {},
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await settlePlayer(tester);
      await tester.tap(find.byTooltip('Play'));
      await settlePlayer(tester);
      expect(
        speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['index'],
        stale ? 0 : 1,
      );
      await tester.pumpWidget(const SizedBox());
      await settlePlayer(tester);
    });
  }
  for (final entry in {
    'en-US': 'en-GB',
    'es-ES': 'es-MX',
    'it-IT': 'it',
  }.entries) {
    testWidgets(
      'selected offline voice uses its actual locale: ${entry.value}',
      (tester) async {
        speech.voiceLocaleOverride = entry.value;
        await tester.runAsync(
          () => store.setMeta(
            'audio_preferences',
            jsonEncode({'version': 1, 'locale': entry.key, 'rate': 1}),
          ),
        );
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: SpeechPlayer(
                repo: repo,
                document: doc,
                passages: (doc['passages'] as List)
                    .cast<Map<String, dynamic>>(),
                display: (p) => ReaderText(p['text']),
                transport: speech,
                preferences: DictationLanguage(
                  read: () async => entry.key,
                  write: (_) async {},
                ),
                onClose: () {},
                onFollow: (_) {},
                onSpoken: (_) {},
              ),
            ),
          ),
        );
        for (
          var i = 0;
          i < 100 && !speech.calls.any((c) => c.$1 == 'voices');
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        await settlePlayer(tester);
        tester
            .state<SpeechPlayerState>(find.byType(SpeechPlayer))
            .openSettings();
        await settlePlayer(tester);
        expect(find.text('Installed voice · ${entry.value}'), findsOneWidget);
        await tester.tapAt(const Offset(5, 80));
        await settlePlayer(tester);
        await tester.tap(find.byTooltip('Play'));
        await settlePlayer(tester);
        expect(
          speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['locale'],
          entry.value,
        );
        tester
            .state<SpeechPlayerState>(find.byType(SpeechPlayer))
            .openSettings();
        await settlePlayer(tester);
        await tester.ensureVisible(find.text('System speech settings'));
        await tester.tap(find.text('System speech settings'));
        await settlePlayer(tester);
        expect(speech.calls.last.$1, 'speechSettings');
        await tester.tapAt(const Offset(5, 80));
        await settlePlayer(tester);
        await tester.pumpWidget(const SizedBox());
        await settlePlayer(tester);
      },
    );
  }
}
