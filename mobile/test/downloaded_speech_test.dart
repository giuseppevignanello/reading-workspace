import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/downloaded_speech.dart';
import 'package:mobile/audio/audio_coordinator.dart';
import 'package:mobile/audio/native_speech.dart';
import 'package:mobile/audio/voice_pack_catalog.dart';
import 'package:mobile/audio/voice_pack_store.dart';
import 'package:mobile/audio/voice_synthesizer.dart';
import 'package:mobile/audio/speech_text.dart';
import 'package:mobile/widgets/reader_text.dart';

class MediaBridge implements SpeechTransport {
  final stream = StreamController<Map<String, dynamic>>.broadcast(sync: true);
  final calls = <({String method, Map<String, dynamic> args})>[];
  bool emitStops = false;
  @override
  Stream<Map<String, dynamic>> get events => stream.stream;
  @override
  Future<dynamic> call(String method, [Map<String, dynamic>? arguments]) async {
    calls.add((method: method, args: arguments ?? {}));
    if (method == 'voices') return [];
    if (method == 'stop' && emitStops) {
      stream.add({'type': 'stopped', 'session': arguments!['session']});
    }
    return null;
  }
}

class TestSynthesizer implements VoiceSynthesizer {
  final generated = <String>[];
  Completer<void>? generationGate, closeGate;
  bool closing = false, closed = false;
  @override
  Future<void> generate(String text, String filename, double speed) async {
    generated.add(text);
    await generationGate?.future;
    await File(filename).writeAsBytes(List.filled(100, 0));
  }

  @override
  Future<void> close() async {
    closing = true;
    await closeGate?.future;
    closed = true;
  }
}

Future<void> eventually(bool Function() predicate) async {
  final watch = Stopwatch()..start();
  while (!predicate()) {
    if (watch.elapsed > const Duration(seconds: 3)) {
      fail('Condition did not complete');
    }
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late VoicePackStore packs;
  late MediaBridge bridge;
  late DownloadedSpeech speech;
  late StreamSubscription<Map<String, dynamic>> subscription;
  final workers = <TestSynthesizer>[];
  final pack = voicePacks.first;
  Map<String, dynamic> request(String id) => {
    'session': id,
    'voice': pack.voiceId,
    'locale': pack.locale,
    'chunks': List.generate(10, (i) => 'Sentence $i.'),
    'index': 0,
    'rate': 1.0,
    'sleepMinutes': 0,
  };
  setUp(() async {
    root = await Directory.systemTemp.createTemp('downloaded-speech-test-');
    packs = VoicePackStore(root: () async => root, catalog: [pack]);
    await packs.load();
    packs.installed[pack.id] = root.path;
    bridge = MediaBridge();
    workers.clear();
    speech = DownloadedSpeech(
      bridge,
      packs,
      temporaryDirectory: () async => root,
      openSynthesizer: (_, _) async {
        final worker = TestSynthesizer();
        workers.add(worker);
        return worker;
      },
    );
    subscription = speech.events.listen((_) {});
  });
  tearDown(() async {
    await speech.call('stopAll');
    await subscription.cancel();
    await bridge.stream.close();
    await root.delete(recursive: true);
  });

  test('initial model failure survives native Stop in the reader', () async {
    bridge.emitStops = true;
    await subscription.cancel();
    speech = DownloadedSpeech(
      bridge,
      packs,
      temporaryDirectory: () async => root,
      openSynthesizer: (_, _) async => throw StateError('Model load failed'),
    );
    subscription = speech.events.listen((_) {});
    final audio = AudioCoordinator(
      transport: speech,
      chunks: speechChunks('p1', ReaderText('Una frase.')),
      savePosition: (_) async {},
    );
    await audio.start(
      voice: SpeechVoice(pack.voiceId, pack.name, pack.locale),
      rate: 1,
    );
    await Future<void>.delayed(Duration.zero);
    expect(audio.state, ListeningState.failed);
    expect(audio.error, 'playback_synthesis');
    expect(bridge.calls.where((c) => c.method == 'stop'), isNotEmpty);
    expect(await root.list().toList(), isEmpty);
    audio.dispose();
  });

  test('native audio waits become session-scoped preparation events', () async {
    final events = <Map<String, dynamic>>[];
    final listener = speech.events.listen(events.add);
    await speech.call('listen', request('waiting'));
    await eventually(() => workers.single.generated.length == 3);
    bridge.stream.add({
      'type': 'audioRequest',
      'session': 'waiting',
      'index': 7,
    });
    await eventually(() => events.any((e) => e['type'] == 'preparing'));
    expect(events.last, {
      'type': 'preparing',
      'session': 'waiting',
      'index': 7,
    });
    expect(events.where((e) => e['type'] == 'audioRequest'), isEmpty);
    await listener.cancel();
  });

  test('only installed same-language packs join OS inventory; missing packs never download', () async {
    expect((await speech.call('voices') as List).single['id'], pack.voiceId);
    expect(await speech.call('voices', {'locale': 'es-ES'}), isEmpty);
    packs.installed.clear();
    expect(await speech.call('voices'), isEmpty);
    await expectLater(
      speech.call('listen', request('missing')),
      throwsA(isA<Exception>()),
    );
    expect(workers, isEmpty);
  });

  test('lookahead is bounded, native receives paths only, seek regenerates and stop cleans PCM', () async {
    await speech.call('listen', request('one'));
    await eventually(
      () => bridge.calls.where((c) => c.method == 'audioFile').length == 3,
    );
    expect(workers.single.generated.length, 3);
    final start = bridge.calls.singleWhere((c) => c.method == 'listenFiles');
    expect(start.args.containsKey('chunks'), isFalse);
    expect(
      start.args.values.whereType<String>().any((v) => v.contains('Sentence')),
      isFalse,
    );
    bridge.stream.add({'type': 'audioRequest', 'session': 'one', 'index': 7});
    final firstFile =
        bridge.calls.firstWhere((c) => c.method == 'audioFile').args['path']
            as String;
    await eventually(
      () => bridge.calls.where((c) => c.method == 'audioFile').length == 6,
    );
    await eventually(() => File(firstFile).parent.listSync().length == 3);
    expect(workers.single.generated.skip(3), [
      'Sentence 7.',
      'Sentence 8.',
      'Sentence 9.',
    ]);
    await speech.call('stop', {'session': 'one'});
    expect(workers.single.closed, isTrue);
    expect(await root.list().toList(), isEmpty);
  });

  test(
    'a late event from an old session cannot advance new synthesis',
    () async {
      await speech.call('listen', request('new'));
      await eventually(() => workers.single.generated.length == 3);
      bridge.stream.add({'type': 'audioRequest', 'session': 'old', 'index': 8});
      await Future<void>.delayed(Duration.zero);
      expect(workers.single.generated.length, 3);
    },
  );

  test(
    'automatic completion drains the old model before a replacement loads',
    () async {
      await speech.call('listen', request('old'));
      await eventually(
        () => bridge.calls.where((c) => c.method == 'audioFile').length == 3,
      );
      final old = workers.single;
      old.closeGate = Completer<void>();
      bridge.stream.add({'type': 'completed', 'session': 'old', 'index': 9});
      await eventually(() => old.closing);
      final replacement = speech.call('listen', request('new'));
      await Future<void>.delayed(Duration.zero);
      expect(workers.length, 1);
      old.closeGate!.complete();
      await replacement;
      expect(old.closed, isTrue);
      expect(workers.length, 2);
    },
  );

  test('stop during native synthesis waits for completion and never starts playback', () async {
    final gate = Completer<void>();
    speech = DownloadedSpeech(
      bridge,
      packs,
      temporaryDirectory: () async => root,
      openSynthesizer: (_, _) async {
        final worker = TestSynthesizer()..generationGate = gate;
        workers.add(worker);
        return worker;
      },
    );
    await subscription.cancel();
    subscription = speech.events.listen((_) {});
    final start = speech.call('listen', request('slow'));
    await eventually(
      () => workers.isNotEmpty && workers.single.generated.isNotEmpty,
    );
    final stop = speech.call('stop', {'session': 'slow'});
    gate.complete();
    await start;
    await stop;
    expect(bridge.calls.where((c) => c.method == 'audioFile'), isEmpty);
    expect(workers.single.closed, isTrue);
    expect(await root.list().toList(), isEmpty);
  });

  test(
    'bounded narration preserves original Unicode code-point projection',
    () {
      final text = '${List.filled(180, 'Parola 😀 català.').join(' ')} Fine.';
      final chunks = speechChunks('p1', ReaderText(text), maxChars: 400);
      expect(chunks.every((c) => c.text.length <= 401), isTrue);
      for (final chunk in chunks) {
        final source = chunk.source;
        expect(
          String.fromCharCodes(
            text.runes.skip(source.start).take(source.end - source.start),
          ),
          source.quote,
        );
        expect(chunk.text, source.quote);
      }
    },
  );
}
