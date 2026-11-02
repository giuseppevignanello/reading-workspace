// Run from this project: dart run tool/voice_benchmark.dart /path/to/extracted/packs
// Assets must already exist. This tool never downloads anything.
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:mobile/audio/voice_pack_catalog.dart';
import 'package:mobile/audio/voice_synthesizer.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Usage: dart run tool/voice_benchmark.dart EXTRACTED_PACKS_DIRECTORY [NATIVE_LIBRARY_DIRECTORY]',
    );
    exitCode = 64;
    return;
  }
  const samples = {
    'it-IT': 'La lettura resta sul tuo telefono. Oggi leggiamo un articolo e prendiamo alcune note, senza collegarci a internet.',
    'es-ES': 'La lectura permanece en tu teléfono. Hoy leemos un artículo y tomamos algunas notas, sin conectarnos a internet.',
    'ca-ES': 'La lectura es queda al teu telèfon. Avui llegim un article i prenem algunes notes, sense connectar-nos a internet.',
    'en-US': 'Reading stays on your phone. Today we read an article and take a few notes, without connecting to the internet.',
  };
  for (final pack in voicePacks) {
    final watch = Stopwatch()..start();
    final worker = await PiperSynthesizer.open(
      p.join(args.first, pack.directory),
      pack.model,
      libraryDirectory: args.length == 2 ? args[1] : null,
    );
    final loadMs = watch.elapsedMilliseconds;
    final output = p.join(args.first, '${pack.locale}-sample.wav');
    try {
      watch.reset();
      await worker.generate(samples[pack.locale]!, output, 1);
      final bytes = await File(output).length();
      if (bytes <= 44) throw StateError('Empty WAV');
      // The curated packs produce 22,050 Hz mono PCM16 WAVs.
      final seconds = (bytes - 44) / (22050 * 2);
      stdout.writeln(
        jsonEncode({
          'locale': pack.locale,
          'load_ms': loadMs,
          'synthesis_ms': watch.elapsedMilliseconds,
          'audio_seconds': seconds,
          'rtf': watch.elapsedMilliseconds / 1000 / seconds,
          'wav': output,
          'platform': Platform.operatingSystem,
        }),
      );
    } finally {
      await worker.close();
    }
  }
}
