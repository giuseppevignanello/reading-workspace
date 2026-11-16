import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/voice_synthesizer.dart';

const modelDirectory = String.fromEnvironment('SUPER_TONIC_MODEL_DIR');
const libraryDirectory = String.fromEnvironment('SHERPA_LIBRARY_DIR');

void main() {
  test(
    'Supertonic int8 loads and synthesizes a local WAV',
    () async {
      final output = await Directory.systemTemp.createTemp('supertonic-test-');
      final wav = File('${output.path}/sample.wav');
      final synthesizer = await PiperSynthesizer.openSupertonic(
        modelDirectory,
        'it',
        libraryDirectory: libraryDirectory.isEmpty ? null : libraryDirectory,
      );
      try {
        await synthesizer.generateWithOptions(
          'Questa è una frase di verifica.',
          wav.path,
          1,
          speakerId: 5,
          language: 'it',
        );
        expect(await wav.length(), greaterThan(44));
      } finally {
        await synthesizer.close();
        await output.delete(recursive: true);
      }
    },
    skip: modelDirectory.isEmpty
        ? 'Pass --dart-define=SUPER_TONIC_MODEL_DIR=PATH to the extracted model'
        : false,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
