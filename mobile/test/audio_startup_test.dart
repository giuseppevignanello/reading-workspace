import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/audio_coordinator.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/audio/speech_text.dart';
import 'package:mobile/widgets/reader_text.dart';

class StartupTransport implements SpeechTransport {
  final stream = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final starts = <Map<String, dynamic>>[];
  final stopped = <String>[];
  final commands = <String>[];
  Completer<void> ready = Completer<void>();
  final cleanup = Completer<void>();
  bool delayCleanup = false;

  @override
  Stream<Map<String, dynamic>> get events => stream.stream;

  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? arguments]) async {
    final session = arguments!['session'] as String;
    if (method == 'listen') {
      starts.add(arguments);
      await ready.future;
    } else if (method == 'stop') {
      stopped.add(session);
      stream.add({'type': 'stopped', 'session': session});
      if (delayCleanup) await cleanup.future;
    } else {
      commands.add(method);
    }
  }

  void emit(String type, [String? reason]) => stream.add({
    'type': type,
    'session': starts.last['session'],
    'index': 0,
    'reason': ?reason,
  });
}

const localVoice = SpeechVoice('local-piper:it-paola-v1', 'Paola', 'it-IT');
const systemVoice = SpeechVoice('system', 'OS', 'it-IT');

void main() {
  late StartupTransport transport;
  late AudioCoordinator audio;
  void initialize() {
    transport = StartupTransport();
    audio = AudioCoordinator(
      transport: transport,
      chunks: speechChunks('p1', ReaderText('Una frase di prova.')),
      savePosition: (_) async {},
    );
  }

  Future<void> cleanup() async {
    transport.delayCleanup = false;
    if (!transport.ready.isCompleted) transport.ready.complete();
    if (!transport.cleanup.isCompleted) transport.cleanup.complete();
    await audio.stop();
    audio.dispose();
    await transport.stream.close();
  }

  testWidgets('cold local synthesis can start after the old 15 second limit', (
    tester,
  ) async {
    initialize();
    final start = audio.start(voice: localVoice, rate: 1);
    await tester.pump(const Duration(seconds: 20));
    expect(audio.state, ListeningState.preparing);
    expect(transport.stopped, isEmpty);
    transport.emit('playing');
    transport.ready.complete();
    await start;
    expect(audio.state, ListeningState.playing);
    expect(audio.error, isNull);
    await cleanup();
  });

  for (final voice in [systemVoice, localVoice]) {
    testWidgets('${voice.name} timeout survives Stop and slow cleanup', (
      tester,
    ) async {
      initialize();
      transport.delayCleanup = true;
      final start = audio.start(voice: voice, rate: 1);
      await tester.pump(Duration(seconds: voice == localVoice ? 120 : 15));
      expect(transport.stopped, [transport.starts.single['session']]);
      expect(audio.state, ListeningState.failed);
      expect(audio.error, 'playback_failed');
      transport.emit('playing');
      expect(audio.state, ListeningState.failed);
      transport.ready.complete();
      transport.cleanup.complete();
      await start;
      expect(audio.state, ListeningState.failed);
      await cleanup();
    });
  }

  testWidgets('synthesis failure keeps its reason and allows explicit retry', (
    tester,
  ) async {
    initialize();
    final start = audio.start(voice: localVoice, rate: 1);
    transport.ready.completeError(
      PlatformException(code: 'playback_synthesis'),
    );
    await start;
    expect(audio.state, ListeningState.failed);
    expect(audio.error, 'playback_synthesis');
    expect(transport.stopped, hasLength(1));
    transport.ready = Completer<void>()..complete();
    await audio.start(voice: localVoice, rate: 1);
    transport.emit('playing');
    expect(audio.state, ListeningState.playing);
    expect(audio.error, isNull);
    expect(transport.starts, hasLength(2));
    await cleanup();
  });

  testWidgets('native error is terminal despite later stopped/playing events', (
    tester,
  ) async {
    initialize();
    final start = audio.start(voice: localVoice, rate: 1);
    transport.ready.complete();
    await start;
    transport.emit('error', 'playback_output');
    transport.emit('stopped');
    transport.emit('playing');
    expect(audio.state, ListeningState.failed);
    expect(audio.error, 'playback_output');
    await cleanup();
  });

  testWidgets('buffer events expose prepared audio progress', (tester) async {
    initialize();
    transport.ready.complete();
    await audio.start(voice: localVoice, rate: 1);
    transport.stream.add({
      'type': 'buffer',
      'session': transport.starts.single['session'],
      'index': 0,
      'bufferedThrough': 6,
      'bufferedTotal': 20,
    });
    expect(audio.bufferedThrough, 6);
    expect(audio.bufferedTotal, 20);
    expect(audio.bufferFraction, closeTo(.35, .001));
    await cleanup();
  });

  testWidgets('resume keeps the existing prepared session', (tester) async {
    initialize();
    transport.ready.complete();
    await audio.start(voice: localVoice, rate: 1);
    transport.emit('playing');
    transport.emit('paused');
    await audio.command('resume');
    expect(transport.commands, contains('resume'));
    expect(transport.starts, hasLength(1));
    await cleanup();
  });
}
