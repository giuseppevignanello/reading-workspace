import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/audio_coordinator.dart';
import 'package:mobile/audio/dictation_dialog.dart';
import 'package:mobile/audio/dictation_language.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/audio/speech_text.dart';
import 'package:mobile/audio/speech_copy.dart';
import 'package:mobile/widgets/reader_text.dart';

class FakeSpeech implements SpeechTransport {
  final controller = StreamController<Map<String, dynamic>>.broadcast(
    sync: true,
  );
  final calls = <(String, Map<String, dynamic>?)>[];
  bool available = true;
  String? failureCode;
  String? playbackFailureCode;
  Completer<void>? dictateReady;
  bool awaitsReady = false, readyBeforeReply = false;
  @override
  Stream<Map<String, dynamic>> get events => controller.stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? arguments]) async {
    calls.add((method, arguments));
    if (method == 'listen' && playbackFailureCode != null) {
      throw PlatformException(code: playbackFailureCode!);
    }
    if (method == 'dictationAvailable') return available;
    if (method == 'speechStatus') {
      return {'device': 'Samsung test device', 'os': 'Android 11 (API 30)'};
    }
    if (method == 'dictate' && failureCode != null) {
      throw PlatformException(code: failureCode!);
    }
    if (method == 'dictate') {
      if (readyBeforeReply) {
        controller.add({
          'type': 'dictationReady',
          'session': arguments!['session'],
        });
      }
      await dictateReady?.future;
      if (awaitsReady) return {'awaitsReady': true};
    }
    return null;
  }

  String session(String method) =>
      calls.lastWhere((c) => c.$1 == method).$2!['session'] as String;
}

void main() {
  for (final early in [false, true]) {
    testWidgets(
      'microphone readiness ${early ? 'before' : 'after'} reply preserves opening words',
      (tester) async {
        final bridge = FakeSpeech()
          ..awaitsReady = true
          ..readyBeforeReply = early;
        final preferences = DictationLanguage(
          read: () async => 'it-IT',
          write: (_) async {},
        );
        String? captured;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DictationDialog(
                transport: bridge,
                preferences: preferences,
                inlineCapture: true,
                onCaptured: (value) => captured = value,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final token = bridge.session('dictate');
        if (!early) {
          expect(
            find.text('Preparing microphone… Wait before speaking.'),
            findsOneWidget,
          );
          expect(find.text('Listening…'), findsNothing);
          bridge.controller.add({'type': 'dictationReady', 'session': 'stale'});
          await tester.pump();
          expect(find.text('Listening…'), findsNothing);
          await tester.pump(const Duration(seconds: 4));
          bridge.controller.add({'type': 'dictationReady', 'session': token});
          await tester.pump();
        }
        expect(find.text('Listening…'), findsOneWidget);
        bridge.controller.add({
          'type': 'transcript',
          'session': token,
          'text': 'Le prime parole',
          'final': false,
        });
        bridge.controller.add({'type': 'dictationReady', 'session': token});
        await tester.tap(find.text('Finish dictation'));
        await tester.pump();
        // A duplicate ready callback during finalization must not reopen capture.
        bridge.controller.add({'type': 'dictationReady', 'session': token});
        await tester.pump();
        expect(find.text('Listening…'), findsNothing);
        bridge.controller.add({
          'type': 'transcript',
          'session': token,
          'text': 'Le prime parole e il resto.',
          'final': true,
        });
        await tester.pump();
        expect(captured, 'Le prime parole e il resto.');
        await tester.pumpWidget(const SizedBox());
        preferences.dispose();
        await bridge.controller.close();
      },
    );
  }

  testWidgets(
    'missing readiness times out and a late callback cannot reopen capture',
    (tester) async {
      final bridge = FakeSpeech()..awaitsReady = true;
      final preferences = DictationLanguage(
        read: () async => 'it-IT',
        write: (_) async {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: bridge,
              preferences: preferences,
              inlineCapture: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final token = bridge.session('dictate');
      await tester.pump(const Duration(seconds: 45));
      await tester.pumpAndSettle();
      expect(bridge.session('cancelDictation'), token);
      bridge.controller.add({'type': 'dictationReady', 'session': token});
      await tester.pump();
      expect(find.text('Listening…'), findsNothing);
      expect(
        find.text(
          'The microphone could not start. Check microphone access and try again.',
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
      await bridge.controller.close();
    },
  );

  testWidgets(
    'system permission activity does not cancel preparing dictation; active background capture still cancels',
    (tester) async {
      final bridge = FakeSpeech()..dictateReady = Completer<void>();
      final preferences = DictationLanguage(
        read: () async => 'it-IT',
        write: (_) async {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: bridge,
              preferences: preferences,
              inlineCapture: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final token = bridge.session('dictate');
      bridge.controller.add({
        'type': 'dictationPermission',
        'session': token,
        'active': true,
      });
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(bridge.calls.where((c) => c.$1 == 'cancelDictation'), isEmpty);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      bridge.controller.add({
        'type': 'dictationPermission',
        'session': token,
        'active': false,
      });
      bridge.dictateReady!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Finish dictation'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pumpAndSettle();
      expect(
        bridge.calls.where((c) => c.$1 == 'cancelDictation'),
        hasLength(1),
      );
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(const SizedBox());
      preferences.dispose();
      await bridge.controller.close();
    },
  );
  for (final locale in ['en-US', 'en-GB', 'it-IT', 'es-ES']) {
    testWidgets('inline capture starts once using global $locale', (
      tester,
    ) async {
      final bridge = FakeSpeech();
      final preferences = DictationLanguage(
        read: () async => locale,
        write: (_) async {},
      );
      String? captured;
      var completions = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: bridge,
              preferences: preferences,
              inlineCapture: true,
              onCaptured: (value) {
                captured = value;
                completions++;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Start dictation'), findsNothing);
      expect(bridge.calls.where((c) => c.$1 == 'dictate'), hasLength(1));
      expect(bridge.calls.last.$2!['locale'], locale);
      final session = bridge.session('dictate');
      bridge.controller.add({
        'type': 'transcript',
        'session': session,
        'text': 'A partial note',
        'final': false,
      });
      await tester.tap(find.text('Finish dictation'));
      await tester.pump();
      expect(completions, 0);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(captured, 'A partial note');
      expect(completions, 1);
      expect(
        bridge.calls.where((c) => c.$1 == 'cancelDictation'),
        hasLength(1),
      );
      bridge.controller.add({
        'type': 'transcript',
        'session': session,
        'text': 'Late',
        'final': true,
      });
      await tester.pump();
      expect(completions, 1);
      await tester.pumpWidget(const SizedBox());
      await bridge.controller.close();
      preferences.dispose();
    });
  }
  testWidgets('inline capture discard cancels microphone and returns no text', (
    tester,
  ) async {
    final bridge = FakeSpeech();
    final preferences = DictationLanguage(
      read: () async => 'it-IT',
      write: (_) async {},
    );
    final captured = <String?>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DictationDialog(
            transport: bridge,
            preferences: preferences,
            inlineCapture: true,
            onCaptured: captured.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(captured, [null]);
    expect(bridge.calls.last.$1, 'cancelDictation');
    await tester.pumpWidget(const SizedBox());
    await bridge.controller.close();
    preferences.dispose();
  });
  testWidgets(
    'missing local recognizer is distinct from reading voice packages',
    (tester) async {
      final bridge = FakeSpeech()..available = false;
      final preferences = DictationLanguage(
        read: () async => 'it-IT',
        write: (_) async {},
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: bridge,
              preferences: preferences,
              inlineCapture: true,
              onCaptured: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Installed reading voices are separate'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        find.text('Samsung test device · Android 11 (API 30)'),
        findsOneWidget,
      );
      expect(bridge.calls.where((c) => c.$1 == 'dictate'), isEmpty);
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(
        bridge.calls.where((c) => c.$1 == 'dictationAvailable'),
        hasLength(2),
      );
      await tester.pumpWidget(const SizedBox());
      await bridge.controller.close();
      preferences.dispose();
    },
  );
  test(
    'spoken sentences retain exact Unicode source and hidden margin provenance',
    () {
      const raw =
          'Header\n😀 Dr. Rossi legge inter-\nnazionale. ¡Hola! Fine.\nFooter';
      final view = ReaderText(
        raw,
        reflow: true,
        omitted: [
          (start: 0, end: 7),
          (start: raw.indexOf('Footer'), end: raw.length),
        ],
      );
      final chunks = speechChunks('p1', view);
      expect(chunks.map((c) => c.text), [
        '😀 Dr. Rossi legge internazionale.',
        '¡Hola!',
        'Fine.',
      ]);
      expect(
        chunks.first.source.quote,
        '😀 Dr. Rossi legge inter-\nnazionale.',
      );
      expect(chunks.first.source.start, 7);
      expect(chunks.first.range(0, 2)!.quote, '😀');
      expect(chunks.first.range(-1, 2), isNull);
      for (final c in chunks) {
        expect(
          String.fromCharCodes(
            raw.runes.skip(c.source.start).take(c.source.end - c.source.start),
          ),
          c.source.quote,
        );
      }
    },
  );
  for (final newline in ['\n', '\r\n', '\r', '\u2028']) {
    test(
      'PDF narration rejoins physical lines and division markers: $newline',
      () {
        final raw =
            'Header$newline😀 La lettura inter-$newline'
            'nazionale prosegue${newline}senza pause. Fine.$newline$newline'
            'Nuovo para\u0002grafo. Footer';
        final view = ReaderText(
          raw,
          pdf: true,
          reflow: true,
          omitted: [
            (start: 0, end: 'Header$newline'.length),
            (start: raw.indexOf(' Footer'), end: raw.length),
          ],
        );
        final chunks = speechChunks('page1', view, maxChars: 400);
        expect(chunks.map((c) => c.text), [
          '😀 La lettura internazionale prosegue senza pause.',
          'Fine.',
          'Nuovo paragrafo.',
        ]);
        expect(chunks.first.source.start, 'Header$newline'.runes.length);
        expect(chunks.first.source.quote, contains('inter-$newline'));
        expect(chunks.last.source.quote, 'Nuovo para\u0002grafo.');
        final wordStart = chunks.first.text.indexOf('internazionale');
        expect(
          chunks.first.range(wordStart, wordStart + 14)!.quote,
          'inter-${newline}nazionale',
        );
        expect(ReaderText(raw, pdf: true).text, raw.replaceAll('\u0002', ''));
      },
    );
  }

  test('bounded chunks preserve decimals, abbreviations, emoji and combining marks', () {
    final raw = 'Sig. Rossi: 3.14 euro. Next sentence! ${'😀e\u0301' * 1300}';
    final chunks = speechChunks('p1', ReaderText(raw));
    expect(chunks.first.text, 'Sig. Rossi: 3.14 euro.');
    expect(chunks.every((c) => c.text.length <= 1802), true);
    expect(chunks.every((c) => !c.text.contains('\ufffd')), true);
    expect(
      chunks.map((c) => c.text).join(' ').replaceAll(' ', ''),
      raw.replaceAll(' ', ''),
    );
    expect(speechChunks('empty', ReaderText('  \n ')), isEmpty);
  });
  test(
    'only current session advances audio; queued text never advances progress',
    () async {
      final bridge = FakeSpeech();
      final saved = <int>[];
      final audio = AudioCoordinator(
        transport: bridge,
        chunks: speechChunks('p1', ReaderText('One. Two. Three.')),
        savePosition: (i) async {
          saved.add(i);
        },
      );
      const voice = SpeechVoice('installed', 'Installed', 'it-IT');
      await audio.start(voice: voice, rate: 1);
      final old = bridge.session('listen');
      expect(saved, isEmpty);
      bridge.controller.add({'type': 'playing', 'session': old, 'index': 0});
      await audio.start(voice: voice, rate: 1, from: 2);
      final current = bridge.session('listen');
      bridge.controller.add({'type': 'playing', 'session': old, 'index': 1});
      expect(audio.index, 2);
      bridge.controller.add({
        'type': 'playing',
        'session': current,
        'index': 2,
      });
      bridge.controller.add({'type': 'paused', 'session': current, 'index': 2});
      expect(audio.state, ListeningState.paused);
      await audio.stop();
      bridge.controller.add({
        'type': 'playing',
        'session': current,
        'index': 0,
      });
      expect(audio.state, ListeningState.idle);
      expect(saved, [0, 2, 2]);
      expect(bridge.calls.map((c) => c.$1).toSet(), {'listen', 'stop'});
      audio.dispose();
      await bridge.controller.close();
    },
  );
  test(
    'playback preserves typed native failures and ignores stale failures',
    () async {
      final bridge = FakeSpeech();
      final saved = <int>[];
      final audio = AudioCoordinator(
        transport: bridge,
        chunks: speechChunks('p', ReaderText('Una frase.')),
        savePosition: (index) async {
          saved.add(index);
        },
      );
      const italian = SpeechVoice('samsung::it', 'Italiano', 'it-IT');
      await audio.start(voice: italian, rate: 1);
      final old = bridge.session('listen');
      for (final reason in [
        'playback_voice_rejected',
        'playback_assets',
        'playback_output',
        'playback_audio_focus',
        'playback_synthesis',
        'playback_service',
        'unknown native content',
      ]) {
        await audio.start(voice: italian, rate: 1);
        final session = bridge.session('listen');
        bridge.controller.add({
          'session': old,
          'type': 'error',
          'reason': 'playback_assets',
        });
        expect(audio.state, ListeningState.preparing);
        bridge.controller.add({
          'session': session,
          'type': 'error',
          'reason': reason,
        });
        expect(audio.state, ListeningState.failed);
        expect(audio.error, playbackErrorKey(reason));
        expect(
          SpeechCopy('it').text(audio.error!),
          isNot(contains('modificare il testo')),
        );
      }
      expect(saved, isEmpty);
      bridge.playbackFailureCode = 'playback_voice_rejected';
      await audio.start(voice: italian, rate: 1);
      expect(audio.error, 'playback_voice_rejected');
      expect(bridge.calls.last.$1, 'stop');
      bridge.playbackFailureCode = null;
      await audio.start(voice: italian, rate: 1);
      bridge.controller.add({
        'session': bridge.session('listen'),
        'type': 'playing',
        'index': 0,
        'voice': 'google::it',
      });
      expect(audio.state, ListeningState.playing);
      expect(audio.activeVoiceId, 'google::it');
      expect(audio.error, isNull);
      await audio.stop();
      audio.dispose();
      await bridge.controller.close();
    },
  );
  test('failed audio metadata write is surfaced without changing source or bookmark', () async {
    final bridge = FakeSpeech();
    final audio = AudioCoordinator(
      transport: bridge,
      chunks: speechChunks('p', ReaderText('Text.')),
      savePosition: (_) async {
        throw StateError('disk full');
      },
    );
    await audio.start(voice: const SpeechVoice('v', 'v', 'en-US'), rate: 1);
    bridge.controller.add({
      'type': 'playing',
      'session': bridge.session('listen'),
      'index': 0,
    });
    await audio.stop();
    expect(audio.error, 'position_unsaved');
    audio.dispose();
    await bridge.controller.close();
  });
  testWidgets(
    'unavailable local dictation offers typing and never starts capture',
    (tester) async {
      final bridge = FakeSpeech()..available = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: bridge,
              preferences: DictationLanguage(
                read: () async => null,
                write: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start dictation'));
      await tester.pumpAndSettle();
      expect(find.textContaining('You can still type'), findsOneWidget);
      expect(
        bridge.calls
            .map((c) => c.$1)
            .where((m) => m != 'voices' && m != 'dictationLanguages'),
        ['pause', 'dictationAvailable'],
      );
      await tester.enterText(find.byType(TextField), 'Typed note');
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Insert text'))
            .onPressed,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox());
      await bridge.controller.close();
    },
  );
  testWidgets(
    'partial revisions replace rather than duplicate and final text is editable',
    (tester) async {
      final bridge = FakeSpeech();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DictationDialog(
              transport: bridge,
              preferences: DictationLanguage(
                read: () async => null,
                write: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start dictation'));
      await tester.pumpAndSettle();
      final session = bridge.session('dictate');
      for (final text in ['My', 'My note', 'My revised note']) {
        bridge.controller.add({
          'type': 'transcript',
          'session': session,
          'text': text,
          'final': false,
        });
        await tester.pump();
      }
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'My revised note',
      );
      bridge.controller.add({
        'type': 'transcript',
        'session': 'old',
        'text': 'wrong workspace',
        'final': true,
      });
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, true);
      bridge.controller.add({
        'type': 'transcript',
        'session': session,
        'text': 'My final note.',
        'final': true,
      });
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).readOnly, false);
      await tester.enterText(find.byType(TextField), 'Corrected note');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Corrected note',
      );
      await tester.pumpWidget(const SizedBox());
      await bridge.controller.close();
    },
  );
  testWidgets('background cancels microphone and ignores late transcript', (
    tester,
  ) async {
    final bridge = FakeSpeech();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DictationDialog(
            transport: bridge,
            preferences: DictationLanguage(
              read: () async => null,
              write: (_) async {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start dictation'));
    await tester.pumpAndSettle();
    final session = bridge.session('dictate');
    bridge.controller.add({
      'type': 'transcript',
      'session': session,
      'text': 'Keep this text',
      'final': false,
    });
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(bridge.calls.last.$1, 'cancelDictation');
    bridge.controller.add({
      'type': 'transcript',
      'session': session,
      'text': 'Late text',
      'final': true,
    });
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Keep this text',
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const SizedBox());
    await bridge.controller.close();
  });
  test(
    'dictation language persists across notes and process restarts',
    () async {
      String? saved;
      final first = DictationLanguage(
        read: () async => saved,
        write: (v) async {
          saved = v;
        },
      );
      await first.load();
      await first.choose('it-IT');
      final next = DictationLanguage(
        read: () async => saved,
        write: (v) async {
          saved = v;
        },
      );
      await next.load();
      expect(next.value, 'it-IT');
      await next.choose('es-ES');
      expect(saved, 'es-ES');
      expect(() => next.choose('unapproved'), throwsArgumentError);
      first.dispose();
      next.dispose();
    },
  );
  test('a late preference read cannot overwrite a new global choice; failed writes recover', () async {
    final pending = Completer<String?>();
    var attempts = 0;
    final preferences = DictationLanguage(
      read: () => pending.future,
      write: (_) async {
        if (++attempts == 1) throw StateError('storage unavailable');
      },
    );
    final loaded = preferences.load();
    await expectLater(preferences.choose('it-IT'), throwsStateError);
    pending.complete('en-GB');
    await loaded;
    expect(preferences.value, 'it-IT');
    await preferences.choose('es-ES');
    expect(preferences.value, 'es-ES');
    expect(attempts, 2);
    preferences.dispose();
  });
  test('failed language reads can be retried', () async {
    var attempts = 0;
    final preferences = DictationLanguage(
      read: () {
        if (++attempts == 1) throw StateError('temporary failure');
        return Future.value('it-IT');
      },
      write: (_) async {},
    );
    await expectLater(preferences.load(), throwsStateError);
    await preferences.load();
    expect(preferences.value, 'it-IT');
    preferences.dispose();
  });
  testWidgets(
    'each note uses the global dictation locale without selecting it again',
    (tester) async {
      final bridge = FakeSpeech();
      final preferences = DictationLanguage(
        read: () async => 'it-IT',
        write: (_) async {},
      );
      for (var note = 0; note < 2; note++) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DictationDialog(
                key: ValueKey(note),
                transport: bridge,
                preferences: preferences,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Start dictation'));
        await tester.pumpAndSettle();
        expect(
          bridge.calls.lastWhere((c) => c.$1 == 'dictate').$2!['locale'],
          'it-IT',
        );
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
      preferences.dispose();
      await bridge.controller.close();
    },
  );
  testWidgets('missing offline dictation assets report the real reason', (
    tester,
  ) async {
    final bridge = FakeSpeech()..failureCode = 'assets';
    final preferences = DictationLanguage(
      read: () async => 'it-IT',
      write: (_) async {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DictationDialog(transport: bridge, preferences: preferences),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start dictation'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'The recognizer reported that this language is unavailable offline',
      ),
      findsOneWidget,
    );
    expect(bridge.calls.last.$1, 'cancelDictation');
    await tester.ensureVisible(find.text('System dictation settings'));
    await tester.tap(find.text('System dictation settings'));
    await tester.pumpAndSettle();
    expect(bridge.calls.last.$1, 'speechSettings');
    expect(bridge.calls.last.$2, {'kind': 'dictation'});
    await tester.pumpWidget(const SizedBox());
    preferences.dispose();
    await bridge.controller.close();
  });
}
