import 'dart:async';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'speech_silence.dart';

abstract interface class VoiceSynthesizer {
  Future<void> generate(String text, String filename, double speed);
  Future<void> generateWithOptions(
    String text,
    String filename,
    double speed, {
    int speakerId = 0,
    String? language,
  });
  Future<void> close();
}

/// One model on one worker, two CPU threads. No text/audio crosses a network.
class PiperSynthesizer implements VoiceSynthesizer {
  final SendPort _commands;
  final StreamIterator<dynamic> _responses;
  final ReceivePort _port;
  PiperSynthesizer._(this._commands, this._responses, this._port);

  static Future<PiperSynthesizer> open(
    String directory,
    String model, {
    String? libraryDirectory,
  }) async {
    final port = ReceivePort();
    final replies = StreamIterator<dynamic>(port);
    await Isolate.spawn(_run, port.sendPort);
    await replies.moveNext();
    final worker = PiperSynthesizer._(
      replies.current as SendPort,
      replies,
      port,
    );
    try {
      await worker._request(['load', directory, model, ?libraryDirectory]);
      return worker;
    } catch (_) {
      await worker.close();
      rethrow;
    }
  }

  static Future<PiperSynthesizer> openSupertonic(
    String directory,
    String language, {
    String? libraryDirectory,
  }) async {
    final port = ReceivePort();
    final replies = StreamIterator<dynamic>(port);
    await Isolate.spawn(_run, port.sendPort);
    final worker = PiperSynthesizer._(
      (await replies.moveNext() ? replies.current : null) as SendPort,
      replies,
      port,
    );
    try {
      await worker._request([
        'load-supertonic',
        directory,
        language,
        ?libraryDirectory,
      ]);
      return worker;
    } catch (_) {
      await worker.close();
      rethrow;
    }
  }

  Future<void> _request(List<Object> request) async {
    _commands.send(request);
    if (!await _responses.moveNext() || _responses.current != true) {
      throw StateError('Local voice synthesis failed');
    }
  }

  @override
  Future<void> generate(String text, String filename, double speed) =>
      _request(['generate', text, filename, speed]);

  @override
  Future<void> generateWithOptions(
    String text,
    String filename,
    double speed, {
    int speakerId = 0,
    String? language,
  }) =>
      _request(['generate', text, filename, speed, speakerId, language ?? '']);
  @override
  Future<void> close() async {
    try {
      await _request(['close']);
    } finally {
      await _responses.cancel();
      _port.close();
    }
  }

  static void _run(SendPort replies) async {
    final commands = ReceivePort();
    replies.send(commands.sendPort);
    sherpa.OfflineTts? engine;
    var supertonic = false;
    String? supertonicLanguage;
    await for (final value in commands) {
      final args = value as List;
      try {
        switch (args[0]) {
          case 'load':
            supertonic = false;
            supertonicLanguage = null;
            sherpa.initBindings(args.length > 3 ? args[3] as String : null);
            final directory = args[1] as String;
            engine = sherpa.OfflineTts(
              sherpa.OfflineTtsConfig(
                model: sherpa.OfflineTtsModelConfig(
                  vits: sherpa.OfflineTtsVitsModelConfig(
                    model: p.join(directory, args[2] as String),
                    tokens: p.join(directory, 'tokens.txt'),
                    dataDir: p.join(directory, 'espeak-ng-data'),
                  ),
                  numThreads: 2,
                  provider: 'cpu',
                  debug: false,
                ),
                maxNumSenetences: 1, // Upstream 1.x spelling.
              ),
            );
          case 'load-supertonic':
            supertonic = true;
            supertonicLanguage = args[2] as String;
            sherpa.initBindings(args.length > 3 ? args[3] as String : null);
            final directory = args[1] as String;
            engine = sherpa.OfflineTts(
              sherpa.OfflineTtsConfig(
                model: sherpa.OfflineTtsModelConfig(
                  supertonic: sherpa.OfflineTtsSupertonicModelConfig(
                    durationPredictor: p.join(
                      directory,
                      'duration_predictor.int8.onnx',
                    ),
                    textEncoder: p.join(directory, 'text_encoder.int8.onnx'),
                    vectorEstimator: p.join(
                      directory,
                      'vector_estimator.int8.onnx',
                    ),
                    vocoder: p.join(directory, 'vocoder.int8.onnx'),
                    ttsJson: p.join(directory, 'tts.json'),
                    unicodeIndexer: p.join(directory, 'unicode_indexer.bin'),
                    voiceStyle: p.join(directory, 'voice.bin'),
                  ),
                  numThreads: 2,
                  provider: 'cpu',
                  debug: false,
                ),
                maxNumSenetences: 1,
              ),
            );
          case 'generate':
            final audio = supertonic
                ? engine!.generateWithConfig(
                    text: args[1] as String,
                    config: sherpa.OfflineTtsGenerationConfig(
                      sid: args.length > 4 ? args[4] as int : 0,
                      speed: args[3] as double,
                      numSteps: 8,
                      extra: {'lang': supertonicLanguage ?? 'en'},
                    ),
                  )
                : engine!.generate(
                    text: args[1] as String,
                    sid: args.length > 4 ? args[4] as int : 0,
                    speed: args[3] as double,
                  );
            if (audio.samples.isEmpty ||
                !sherpa.writeWave(
                  filename: args[2] as String,
                  samples: trimSpeechPadding(audio.samples, audio.sampleRate),
                  sampleRate: audio.sampleRate,
                )) {
              throw StateError('Empty audio');
            }
          case 'close':
            engine?.free();
            engine = null;
            replies.send(true);
            commands.close();
            return;
        }
        replies.send(true);
      } catch (_) {
        replies.send(false);
      } // Never return text/native diagnostics.
    }
  }
}
