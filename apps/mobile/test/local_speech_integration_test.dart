import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/native_speech.dart';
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
  String? voiceLocaleOverride;
  @override
  Stream<Map<String, dynamic>> get events => stream.stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? args]) async {
    calls.add((method, args));
    if (method == 'dictationAvailable') return true;
    if (method == 'voices') {
      return [
        {
          'id': 'offline',
          'name': 'Installed voice',
          'locale': voiceLocaleOverride ?? args!['locale'],
        },
      ];
    }
    return null;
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
      await tester.pumpAndSettle();
      final rich = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      rich.updateSelection(
        TextSelection.collapsed(offset: rich.document.length - 1),
        q.ChangeSource.local,
      );
      await tester.tap(find.byTooltip('Dictate note'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start dictation'));
      await tester.pumpAndSettle();
      final session = speech.calls
          .lastWhere((c) => c.$1 == 'dictate')
          .$2!['session'];
      speech.stream.add({
        'type': 'transcript',
        'session': session,
        'text': '*literal* dictated words',
        'final': true,
      });
      await tester.pumpAndSettle();
      expect(text.text, '**Existing** ');
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      await tester.tap(find.text('Insert text'));
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Dictate note'));
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play'));
      await tester.pumpAndSettle();
      final call = speech.calls.lastWhere((c) => c.$1 == 'listen').$2!;
      expect(call['chunks'], ['😀 First sentence.', 'Second sentence.']);
      speech.stream.add({
        'type': 'playing',
        'session': call['session'],
        'index': 1,
      });
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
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
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Play'));
      await tester.pumpAndSettle();
      expect(
        speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['index'],
        stale ? 0 : 1,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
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
        await tester.pumpAndSettle();
        expect(find.text('Installed voice · ${entry.value}'), findsOneWidget);
        await tester.tap(find.byTooltip('Play'));
        await tester.pumpAndSettle();
        expect(
          speech.calls.lastWhere((c) => c.$1 == 'listen').$2!['locale'],
          entry.value,
        );
        await tester.tap(find.text('System speech settings'));
        await tester.pumpAndSettle();
        expect(speech.calls.last.$1, 'speechSettings');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      },
    );
  }
}
