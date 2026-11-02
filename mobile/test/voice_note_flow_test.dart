import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/dictation_dialog.dart';
import 'package:mobile/audio/dictation_language.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/audio/voice_note.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/mode.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/note_editor.dart';
import 'package:mobile/widgets/external_source.dart';
import 'package:mobile/widgets/workspace_note_editor.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Speech implements SpeechTransport {
  final stream = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  String? session;
  String? locale;
  String? playbackSession;
  final calls = <String>[];
  @override
  Stream<Map<String, dynamic>> get events => stream.stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? args]) async {
    calls.add(method);
    if (method == 'voices') {
      return [
        {'id': 'offline', 'name': 'Installed voice', 'locale': 'en-US'},
        {'id': 'italian', 'name': 'Italian voice', 'locale': 'it-IT'},
      ];
    }
    if (method == 'detectLanguage') return 'en';
    if (method == 'listen') {
      playbackSession = args!['session'];
      stream.add({
        'type': 'playing',
        'session': playbackSession,
        'index': args['index'],
      });
    }
    if (method == 'pause' && playbackSession != null) {
      stream.add({'type': 'paused', 'session': playbackSession, 'index': 0});
    }
    if (method == 'dictationAvailable') return true;
    if (method == 'dictate') {
      session = args!['session'];
      locale = args['locale'];
    }
    return null;
  }

  void finalText(String value) => stream.add({
    'type': 'transcript',
    'session': session,
    'text': value,
    'final': true,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late LocalStore store;
  late WorkspaceRepository repo;
  late Map<String, dynamic> document;
  late _Speech speech;
  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({'dictation_language': 'it-IT'});
    await dictationLanguage.choose('it-IT');
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    repo = WorkspaceRepository(
      WorkspaceApi(
        client: MockClient((_) async {
          fail('No backend allowed for voice notes');
        }),
      ),
      store,
    );
    document = await repo.importLocal(
      Uint8List.fromList(utf8.encode('😀 First sentence.\nSecond sentence.')),
      'source.txt',
    );
    speech = _Speech();
  });
  tearDown(() async {
    await speech.stream.close();
    await store.db.close();
    repo.api.client.close();
  });
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> reader(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SourceReader(
          document: document,
          repo: repo,
          speechTransport: speech,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await settle(tester);
  }

  test('dictated punctuation is literal portable note text', () {
    const plain = '*words* #title <tag> 1. note';
    final body = voiceNoteBody(plain);
    final rich = noteDocument(body);
    expect(rich.toPlainText(), '$plain\n');
    rich.close();
  });

  Future<Map<String, dynamic>> externalNotebook(WidgetTester tester) async {
    final source = (await tester.runAsync(
      () => repo.createExternalSource(
        'Paper book',
        author: 'Writer',
        citation: 'Edition',
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: ExternalSourceNotebook(
          repo: repo,
          source: source,
          speechTransport: speech,
          onAddToDocument: (_) async {},
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('Speak note'));
    await tester.pumpAndSettle();
    return source;
  }

  testWidgets(
    'external notebook captures immediately and saves reviewed text with external provenance',
    (tester) async {
      final source = await externalNotebook(tester);
      expect(speech.locale, 'it-IT');
      expect(speech.calls.where((c) => c == 'dictate'), hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
      speech.finalText('*An idea*');
      await tester.pumpAndSettle();
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      await tester.enterText(find.byType(TextField), '*A corrected idea* 😀');
      await tester.tap(find.text('Accept'));
      await settle(tester);
      final note = (await tester.runAsync(() => store.all('notes')))!.single;
      expect(note['body'], voiceNoteBody('*A corrected idea* 😀'));
      expect(note['document_id'], source['id']);
      expect(note['metadata_json']['note_key'], isNotEmpty);
      final ref = note['metadata_json']['source_reference'];
      expect(ref['kind'], 'external');
      expect(
        ref['source_uuid'],
        await tester.runAsync(() => store.identity('documents', source['id'])),
      );
      expect(ref['author'], 'Writer');
      expect(ref['citation'], 'Edition');
      expect(ref['locator_json'], isNull);
      expect(ref['quoted_text'], isNull);
      expect(find.byType(DictationDialog), findsNothing);
      expect(find.text('Speak note'), findsOneWidget);
      expect(find.textContaining('A corrected idea'), findsOneWidget);
      await finish(tester);
    },
  );

  testWidgets(
    'external dictation discard and failed-save retry preserve the transcript without duplicates',
    (tester) async {
      await externalNotebook(tester);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      await tester.tap(find.text('Speak note'));
      await tester.pumpAndSettle();
      speech.finalText('Discard this review');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      await tester.tap(find.text('Speak note'));
      await tester.pumpAndSettle();
      speech.finalText('Keep this idea');
      await tester.pumpAndSettle();
      // A temporary editing guard must retain the review for retry.
      final originalMode = repo.mode;
      final originalEntitlement = repo.entitlement;
      repo.entitlement = CloudEntitlement(
        verifiedActive: true,
        endsAt: DateTime.now().toUtc().add(const Duration(days: 1)),
      );
      repo.mode = WorkspaceMode.migrating;
      await tester.tap(find.text('Accept'));
      await settle(tester);
      expect(find.byType(DictationDialog), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Keep this idea',
      );
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      repo.mode = originalMode;
      repo.entitlement = originalEntitlement;
      await tester.tap(find.text('Accept'));
      await settle(tester);
      expect((await tester.runAsync(() => store.all('notes')))!, hasLength(1));
      await finish(tester);
    },
  );
  testWidgets(
    'reader starts capture immediately and reviews editable text before accepting',
    (tester) async {
      await reader(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
      expect(find.text('Speak note'), findsOneWidget);
      expect(find.byType(q.QuillEditor), findsNothing);
      await tester.tap(find.text('Speak note'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.textContaining('Italiano'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(speech.calls.where((c) => c == 'dictate'), hasLength(1));
      expect(speech.locale, 'it-IT');
      speech.finalText('*Spoken* note.');
      await tester.pumpAndSettle();
      expect(find.byType(q.QuillEditor), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(
        find.byType(TextField),
        '*Spoken* corrected note.',
      );
      expect(await tester.runAsync(() => store.all('notes')), isEmpty);
      await tester.tap(find.text('Accept'));
      await settle(tester);
      final notes = (await tester.runAsync(() => store.all('notes')))!;
      expect(notes, hasLength(1));
      final note = notes.single;
      expect(note['body'], voiceNoteBody('*Spoken* corrected note.'));
      expect(note['metadata_json']['note_key'], isNotEmpty);
      final ref = note['metadata_json']['source_reference'];
      expect(ref['content_hash'], document['content_hash']);
      expect(find.byType(DictationDialog), findsNothing);
      expect(find.byType(q.QuillEditor), findsNothing);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Text note'));
      await tester.pumpAndSettle();
      expect(find.byType(q.QuillEditor), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceNoteEditor(repo: repo, note: note),
        ),
      );
      await settle(tester);
      final editor = tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .controller;
      expect(editor.document.toPlainText(), '*Spoken* corrected note.\n');
      editor.replaceText(
        0,
        editor.document.length - 1,
        'Edited later',
        const TextSelection.collapsed(offset: 12),
      );
      await tester.pump();
      await tester.tap(find.text('Save'));
      await settle(tester);
      final edited = (await tester.runAsync(() => store.all('notes')))!.single;
      expect(edited['body'], 'Edited later');
      expect(
        edited['metadata_json']['note_key'],
        note['metadata_json']['note_key'],
      );
      expect(edited['metadata_json']['source_reference'], ref);
      await finish(tester);
    },
  );
  testWidgets(
    'selected source text opens the same voice-note flow and retains exact anchor',
    (tester) async {
      await reader(tester);
      final finder = find.byType(SelectableText).hitTestable().first;
      final selectable = tester.widget<SelectableText>(finder);
      final shown = selectable.data!;
      final editableFinder = find.descendant(
        of: finder,
        matching: find.byType(EditableText),
      );
      final state = tester.state<EditableTextState>(editableFinder);
      final start = shown.indexOf('First');
      state.widget.focusNode.requestFocus();
      await tester.pump();
      state.userUpdateTextEditingValue(
        TextEditingValue(
          text: shown,
          selection: TextSelection(baseOffset: start, extentOffset: start + 5),
        ),
        SelectionChangedCause.longPress,
      );
      await tester.pump();
      final menu = selectable.contextMenuBuilder!(
        tester.element(finder),
        state,
      ) as AdaptiveTextSelectionToolbar;
      menu.buttonItems!.firstWhere((b) => b.label == 'Speak note').onPressed!();
      await tester.pumpAndSettle();
      expect(find.byType(DictationDialog), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(speech.locale, 'it-IT');
      speech.finalText('Thought about this quote');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accept'));
      await settle(tester);
      final note = (await tester.runAsync(() => store.all('notes')))!.single;
      final ref = note['metadata_json']['source_reference'];
      expect(ref['quoted_text'], 'First');
      expect(ref['locator_json']['start'], 2);
      expect(ref['locator_json']['end'], 7);
      expect(ref['content_hash'], document['content_hash']);
      await finish(tester);
    },
  );
  testWidgets('review save failure retains editable transcript for retry', (
    tester,
  ) async {
    var attempts = 0;
    final preferences = DictationLanguage(
      read: () async => 'it-IT',
      write: (_) async {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<String>(
                context: context,
                builder: (_) => DictationDialog(
                  transport: speech,
                  preferences: preferences,
                  speechOnly: true,
                  reviewOnly: true,
                  initialText: 'Keep my note',
                  onSave: (_) async {
                    if (++attempts == 1) throw StateError('disk full');
                  },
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
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(find.text('Keep my note'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(attempts, 1);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.byType(DictationDialog), findsNothing);
    await finish(tester);
    preferences.dispose();
  });
  testWidgets(
    'background and screen-lock lifecycle do not stop reader playback',
    (tester) async {
      await reader(tester);
      await tester.tap(find.byTooltip('Listen offline'));
      await settle(tester);
      await tester.tap(find.byTooltip('Play'));
      await settle(tester);
      expect(find.byTooltip('Pause'), findsOneWidget);
      final stops = speech.calls.where((c) => c == 'stop').length;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await settle(tester);
      expect(speech.calls.where((c) => c == 'stop').length, stops);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(tester);
      expect(find.byTooltip('Pause'), findsOneWidget);
      await tester.tap(find.byTooltip('Pause'));
      await settle(tester);
      expect(speech.calls.last, 'pause');
      await finish(tester);
    },
  );
}
