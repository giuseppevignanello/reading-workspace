import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:mariannmt_wrapper/mariannmt_wrapper.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const translationLanguages = {
  'en': 'English',
  'it': 'Italiano',
  'ca': 'Català',
  'es': 'Español',
};
typedef TranslatedRange = ({String text, int start, int end});

bool _licensesRegistered = false;
void registerTranslationLicenses() {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(
      ['Mozilla Translation models; Marian/Bergamot'],
      'Model sources: https://github.com/mozilla/translations\nRuntime source: https://github.com/core-laboratories/mariannmt_wrapper\n'
      'Models are downloaded unmodified from Mozilla; exact source paths and hashes are retained in installed.json.\n\n'
      '${await rootBundle.loadString('assets/licenses/translation-MPL-2.0.txt')}',
    );
  });
}

/// Sentence-level semantic anchors, always in original Unicode code points.
List<TranslatedRange> translationUnits(String text) {
  final result = <TranslatedRange>[];
  var offset = 0;
  for (final match in RegExp(
    r'[\s\S]+?(?:[.!?]+(?=\s|$)\s*|\n+|$)',
    unicode: true,
  ).allMatches(text)) {
    final value = match.group(0)!;
    result.add((text: value, start: offset, end: offset + value.runes.length));
    offset += value.runes.length;
  }
  if (offset != text.runes.length) {
    throw const FormatException('Invalid sentence boundaries');
  }
  return result;
}

class TranslationModels {
  final Directory? directory;
  final http.Client Function() clientFactory;
  TranslationModels({this.directory, http.Client Function()? clientFactory})
    : clientFactory = clientFactory ?? http.Client.new;
  static const base =
      'https://storage.googleapis.com/moz-fx-translations-data--303e-prod-translations-data';
  Future<Directory> root() async =>
      directory ??
      Directory(
        p.join(
          (await getApplicationSupportDirectory()).path,
          'translation-models',
          'mozilla-v2',
        ),
      );
  List<String> pairs(String source, String target) {
    if (!translationLanguages.containsKey(source) ||
        !translationLanguages.containsKey(target)) {
      throw ArgumentError('Unsupported language');
    }
    if (source == target) return [];
    return source == 'en' || target == 'en'
        ? ['$source-$target']
        : ['$source-en', 'en-$target'];
  }

  Future<Map<String, dynamic>?> installed(String pair) async {
    final dir = await root();
    final marker = File(p.join(dir.path, pair, 'installed.json'));
    if (!await marker.exists()) return null;
    final value =
        jsonDecode(await marker.readAsString()) as Map<String, dynamic>;
    for (final file in (value['files'] as Map).values.cast<Map>()) {
      final local = File(
        p.join(
          dir.path,
          pair,
          p.basename(file['path'] as String).replaceFirst(RegExp(r'\.gz$'), ''),
        ),
      );
      if (!await local.exists() || await local.length() == 0) return null;
    }
    return value;
  }

  Future<void> download(
    String source,
    String target,
    void Function(String) progress,
  ) async {
    final needed = <String>[];
    for (final pair in pairs(source, target)) {
      if (await installed(pair) == null) needed.add(pair);
    }
    if (needed.isEmpty) return;
    final client = clientFactory();
    try {
      progress('Downloading model catalog…');
      final response = await client
          .get(Uri.parse('$base/db/models.json'))
          .timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        throw HttpException('Model catalog HTTP ${response.statusCode}');
      }
      final registry = jsonDecode(response.body) as Map;
      for (final pair in needed) {
        final candidates = (registry['models'][pair] as List?) ?? [];
        final model = candidates
            .cast<Map>()
            .where(
              (m) =>
                  m['architecture'] == 'base-memory' &&
                  m['releaseStatus'] == 'Release',
            )
            .firstOrNull;
        if (model == null) {
          throw StateError('No released base-memory model for $pair');
        }
        final dir = Directory(p.join((await root()).path, pair));
        await dir.create(recursive: true);
        for (final entry in (model['files'] as Map).entries) {
          final meta = entry.value as Map;
          final path = meta['path'] as String;
          if (!path.startsWith('models/$pair/') ||
              path.contains('..') ||
              !path.endsWith('.gz')) {
            throw const FormatException('Invalid model path');
          }
          final name = p.basename(path).replaceFirst(RegExp(r'\.gz$'), '');
          final temp = File(p.join(dir.path, '$name.partial'));
          progress('$pair · $name');
          try {
            final response = await client
                .send(http.Request('GET', Uri.parse('$base/$path')))
                .timeout(const Duration(seconds: 30));
            if (response.statusCode != 200) {
              throw HttpException('$pair/$name HTTP ${response.statusCode}');
            }
            var bytes = 0;
            var lastProgress = 0;
            final decoded = gzip.decoder
                .bind(response.stream.timeout(const Duration(seconds: 45)))
                .map((chunk) {
                  bytes += chunk.length;
                  if (bytes - lastProgress > 1024 * 1024) {
                    lastProgress = bytes;
                    progress(
                      '$pair · ${(bytes / 1048576).toStringAsFixed(1)} MB',
                    );
                  }
                  if (bytes > 100 * 1024 * 1024) {
                    throw const FormatException('Model too large');
                  }
                  return chunk;
                });
            final sink = temp.openWrite();
            try {
              await sink.addStream(decoded);
            } finally {
              await sink.close();
            }
            if (bytes == 0 ||
                (meta['uncompressedSize'] != null &&
                    bytes != meta['uncompressedSize'])) {
              throw const FormatException('Incomplete model');
            }
            if (meta['uncompressedHash'] != null &&
                (await sha256.bind(temp.openRead()).first).toString() !=
                    meta['uncompressedHash']) {
              throw const FormatException('Model checksum mismatch');
            }
            await temp.rename(p.join(dir.path, name));
          } finally {
            if (await temp.exists()) await temp.delete();
          }
        }
        await File(p.join(dir.path, 'LICENSE.txt')).writeAsString(
          await rootBundle.loadString(
            'assets/licenses/translation-MPL-2.0.txt',
          ),
        );
        await File(p.join(dir.path, 'installed.json'))
            .writeAsString(jsonEncode(model));
      }
    } finally {
      client.close();
    }
  }
}

/// JSON is valid YAML. A typed configuration prevents passing YAML booleans
/// to Marian's numeric shortlist flags (parsed by std::stoi in native code).
String nativeTranslationConfig(String model, String vocab, String shortlist) =>
    jsonEncode({
      'models': [model],
      'vocabs': [vocab, vocab],
      'shortlist': [shortlist],
      'beam-size': 2,
      'normalize': 1.0,
      'cpu-threads': 1,
      'workspace': 64,
      'mini-batch-words': 256,
      // BatchingPool aborts unless break * factor <= mini-batch-words.
      // Keep the default output ratio, reduce input chunks instead of RAM.
      'max-length-break': 64,
      'max-length-factor': 3.0,
      'gemm-precision': 'int8shiftAlphaAll',
      'quiet': true,
    });

class TranslationUnavailable implements Exception {
  final String message;
  const TranslationUnavailable(this.message);
  @override
  String toString() => message;
}

/// A process death cannot be caught by Dart. Leave a content-free marker so
/// the next explicit attempt explains the interruption before another retry.
class TranslationSafety {
  final File marker;
  final Future<bool> Function() lowMemory;
  TranslationSafety(this.marker, {Future<bool> Function()? lowMemory})
    : lowMemory = lowMemory ?? deviceLowMemory;

  static Future<bool> deviceLowMemory() async {
    if (!Platform.isAndroid) return false;
    return await const MethodChannel('com.quolivra.app/translation_resources')
            .invokeMethod<bool>('lowMemory') ??
        false;
  }

  Future<T> run<T>(Future<T> Function() job) async {
    if (await marker.exists()) {
      await marker.delete();
      throw const TranslationUnavailable(
        'The previous translation ended unexpectedly. Memory may be insufficient or the local engine may have failed. Close other apps before retrying. Your originals and notes are unchanged.',
      );
    }
    if (await lowMemory()) {
      throw const TranslationUnavailable(
        'Not enough available memory for local translation. Close other apps and try again.',
      );
    }
    await marker.parent.create(recursive: true);
    await marker.writeAsString('running', flush: true);
    try {
      return await job();
    } finally {
      if (await marker.exists()) await marker.delete();
    }
  }
}

/// One shared serialized native job, one direction resident, always unloaded.
class LocalTranslator {
  static Future<void> _queue = Future.value();
  static bool _initialized = false;
  final models = TranslationModels();
  Future<List<String>> translate(
    List<String> inputs,
    String source,
    String target,
  ) {
    final result = Completer<List<String>>();
    _queue = _queue.then((_) async {
      try {
        var output = inputs;
        for (final pair in models.pairs(source, target)) {
          final installed = await models.installed(pair);
          if (installed == null) {
            throw StateError('Download the translation models first');
          }
          final files = installed['files'] as Map;
          final root = (await models.root()).path;
          String file(String key) => p.join(
            root,
            pair,
            p
                .basename((files[key] as Map)['path'] as String)
                .replaceFirst(RegExp(r'\.gz$'), ''),
          );
          final safety = TranslationSafety(
            File(p.join(root, 'native-job.pending')),
          );
          output = await safety.run(() async {
            try {
              if (!_initialized) {
                await MarianTranslator.initializeServiceAsync();
                _initialized = true;
              }
              await MarianTranslator.loadModelAsync(
                nativeTranslationConfig(
                  file('model'),
                  file('vocab'),
                  file('lexicalShortlist'),
                ),
                pair,
              );
              output = await MarianTranslator.translateMultipleAsync(
                output,
                pair,
              );
              if (output.length != inputs.length ||
                  output.any((s) => s.trim().isEmpty)) {
                throw const FormatException('Incomplete translation');
              }
            } finally {
              // The wrapper's reset=true abandons its BlockingService pointer
              // without deleting it. Reuse the idle service, clear model weights.
              await MarianTranslator.cleanupAsync(false);
            }
            return output;
          });
        }
        result.complete(output);
      } catch (e, stack) {
        result.completeError(e, stack);
      }
    });
    return result.future;
  }
}
