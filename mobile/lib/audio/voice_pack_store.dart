import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'voice_pack_catalog.dart';

/// Global, replaceable assets; never part of source records or workspace backups.
class VoicePackStore extends ChangeNotifier {
  VoicePackStore({
    Future<Directory> Function()? root,
    this.catalog = voicePacks,
    this.download = downloadVoicePack,
    this.beforeRemove,
  }) : _root =
           root ??
           (() async => Directory(
             p.join(
               (await getApplicationSupportDirectory()).path,
               'voice-packs',
               'v1',
             ),
           ));
  static final instance = VoicePackStore();
  final Future<Directory> Function() _root;
  final List<VoicePack> catalog;
  final Future<void> Function(VoicePack, File, HttpClient, void Function(int))
  download;
  Future<void> Function()? beforeRemove;
  final installed = <String, String>{};
  final installedBytes = <String, int>{};
  Future<void>? _loaded;
  HttpClient? _client;
  String? active;
  int received = 0;
  bool unpacking = false, _cancelled = false;
  String? error;

  Future<void> load() => _loaded ??= _load().catchError((Object e) {
    _loaded = null;
    throw e;
  });
  Future<void> _load() async {
    final root = await _root();
    await root.create(recursive: true);
    // Interrupted installs are never advertised as available.
    await for (final entity in root.list(followLinks: false)) {
      if (p.basename(entity.path).startsWith('.pending-')) {
        await entity.delete(recursive: true);
      }
    }
    for (final pack in catalog) {
      final dir = Directory(p.join(root.path, pack.id));
      try {
        final marker = jsonDecode(
          await File(p.join(dir.path, 'installed.json')).readAsString(),
        ) as Map;
        final files = marker['files'] as Map;
        if (marker['version'] != 1 ||
            marker['sha256'] != pack.sha256 ||
            files.isEmpty) {
          continue;
        }
        var valid = true;
        for (final entry in files.entries) {
          final name = entry.key as String;
          if (!_safeRelative(name) ||
              await File(p.join(dir.path, name)).length() != entry.value) {
            valid = false;
            break;
          }
        }
        if (!valid || !_hasRequiredFiles(pack, files)) {
          continue;
        }
        installed[pack.id] = p.join(dir.path, pack.directory);
        installedBytes[pack.id] = marker['bytes'] as int;
      } catch (_) {
        /* Missing/incomplete assets stay unavailable. */
      }
    }
    notifyListeners();
  }

  Future<void> install(VoicePack pack) async {
    if (!catalog.contains(pack) || active != null) return;
    // Reserve before awaiting: two taps cannot start two downloads.
    active = pack.id;
    received = 0;
    error = null;
    _cancelled = false;
    notifyListeners();
    Directory? stage;
    try {
      await load();
      if (installed.containsKey(pack.id)) return;
      final root = await _root();
      stage = Directory(p.join(root.path, '.pending-${pack.id}'));
      await stage.create(recursive: true);
      final archive = File(p.join(stage.path, 'download.tar.bz2'));
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 20);
      _client = client;
      if (_cancelled) throw const VoiceDownloadCancelled();
      await download(pack, archive, client, (bytes) {
        received = bytes;
        notifyListeners();
      });
      if (_cancelled) throw const VoiceDownloadCancelled();
      unpacking = true;
      notifyListeners();
      final stagePath = stage.path;
      final manifest = await _unpackOnWorker(pack, stagePath);
      if (_cancelled) throw const VoiceDownloadCancelled();
      await archive.delete();
      await File(p.join(stage.path, 'installed.json'))
          .writeAsString(jsonEncode(manifest), flush: true);
      final target = Directory(p.join(root.path, pack.id));
      if (await target.exists()) await target.delete(recursive: true);
      await stage.rename(target.path); // Publish complete assets atomically.
      installed[pack.id] = p.join(target.path, pack.directory);
      installedBytes[pack.id] = manifest['bytes'] as int;
    } catch (e) {
      if (!_cancelled) error = 'voice_download_failed';
    } finally {
      _client?.close(force: true);
      _client = null;
      if (stage != null && await stage.exists()) {
        await stage.delete(recursive: true);
      }
      active = null;
      unpacking = false;
      notifyListeners();
    }
  }

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  Future<void> remove(VoicePack pack) async {
    if (active != null || !catalog.contains(pack)) return;
    active = pack.id;
    error = null;
    notifyListeners();
    try {
      await beforeRemove
          ?.call(); // Drain inference before deleting model files.
      final root = await _root();
      final dir = Directory(p.join(root.path, pack.id));
      if (await dir.exists()) await dir.delete(recursive: true);
      installed.remove(pack.id);
      installedBytes.remove(pack.id);
    } catch (_) {
      error = 'voice_remove_failed';
    } finally {
      active = null;
      notifyListeners();
    }
  }
}

class VoiceDownloadCancelled implements Exception {
  const VoiceDownloadCancelled();
}

/// Only an explicit Install action reaches this function. No text/IDs/credentials.
Future<void> downloadVoicePack(
  VoicePack pack,
  File output,
  HttpClient client,
  void Function(int) progress,
) async {
  var uri = pack.url;
  const hosts = {
    'github.com',
    'release-assets.githubusercontent.com',
    'objects.githubusercontent.com',
    'github-releases.githubusercontent.com',
  };
  for (var redirects = 0; redirects <= 5; redirects++) {
    if (uri.scheme != 'https' ||
        !hosts.contains(uri.host) ||
        uri.userInfo.isNotEmpty) {
      throw const FormatException('Invalid voice download origin');
    }
    final request = await client
        .getUrl(uri)
        .timeout(const Duration(seconds: 25));
    request.followRedirects = false;
    final response = await request.close().timeout(const Duration(seconds: 25));
    if ({301, 302, 303, 307, 308}.contains(response.statusCode)) {
      final location = response.headers.value(HttpHeaders.locationHeader);
      if (location == null) throw const FormatException('Missing redirect');
      uri = uri.resolve(location);
      await response.drain<void>().timeout(const Duration(seconds: 25));
      continue;
    }
    if (response.statusCode != 200 ||
        (response.contentLength >= 0 &&
            response.contentLength != pack.downloadBytes)) {
      throw const FormatException('Invalid voice download');
    }
    final sink = output.openWrite();
    var size = 0;
    try {
      await for (final data in response.timeout(const Duration(seconds: 25))) {
        size += data.length;
        if (size > pack.downloadBytes) {
          throw const FormatException('Voice too large');
        }
        sink.add(data);
        progress(size);
        // Await the write to bound buffering on slow storage.
        await sink.flush();
      }
    } finally {
      await sink.close();
    }
    if (size != pack.downloadBytes) {
      throw const FormatException('Truncated voice');
    }
    return;
  }
  throw const FormatException('Too many redirects');
}

bool _safeRelative(String name) =>
    name.isNotEmpty &&
    !p.posix.isAbsolute(name) &&
    !name.contains('\\') &&
    !name.split('/').any((part) => part == '..' || part == '.' || part.isEmpty);

// Keep this closure outside the download scope: it must not capture the active
// HttpClient or UI progress callbacks, which cannot cross isolate boundaries.
Future<Map<String, dynamic>> _unpackOnWorker(VoicePack pack, String stage) =>
    Isolate.run(() => unpackVoicePack(pack, stage));

/// Streaming decompression/extraction on a worker; no full archive/model in Dart RAM.
Future<Map<String, dynamic>> unpackVoicePack(
  VoicePack pack,
  String stage,
) async {
  final file = File(p.join(stage, 'download.tar.bz2'));
  if (await file.length() != pack.downloadBytes ||
      (await crypto.sha256.bind(file.openRead()).first).toString() !=
          pack.sha256) {
    throw const FormatException('Voice checksum mismatch');
  }
  final input = InputFileStream(file.path);
  final tarPath = p.join(stage, 'unpacked.tar');
  final tarOutput = OutputFileStream(tarPath);
  try {
    if (!BZip2Decoder().decodeStream(
      input,
      tarOutput,
      verify: true,
      maxOutputSize: pack.maxInstalledBytes,
    )) {
      throw const FormatException('Invalid compressed voice');
    }
  } finally {
    input.closeSync();
    tarOutput.closeSync();
  }
  final tarInput = InputFileStream(tarPath);
  final files = <String, int>{};
  var total = 0, count = 0;
  try {
    TarDecoder().decodeStream(
      tarInput,
      verify: true,
      storeData: true,
      keepEntries: false,
      callback: (entry) {
        final name = entry.name.replaceFirst(RegExp(r'/$'), '');
        if (!_safeRelative(name) ||
            !(name == pack.directory ||
                name.startsWith('${pack.directory}/')) ||
            entry.isSymbolicLink ||
            ++count > 600 ||
            files.containsKey(name)) {
          throw const FormatException('Invalid voice archive entry');
        }
        total += entry.size;
        if (total > pack.maxInstalledBytes) {
          throw const FormatException('Voice expands too far');
        }
        final destination = p.join(stage, name);
        if (!entry.isFile) {
          Directory(destination).createSync(recursive: true);
          return;
        }
        File(destination).parent.createSync(recursive: true);
        final output = OutputFileStream(destination);
        try {
          entry.writeContent(output);
        } finally {
          output.closeSync();
        }
        files[name] = entry.size;
      },
    );
  } finally {
    tarInput.closeSync();
  }
  await File(tarPath).delete();
  final essentials = pack.isSupertonic
      ? [
          'duration_predictor.int8.onnx',
          'text_encoder.int8.onnx',
          'vector_estimator.int8.onnx',
          'vocoder.int8.onnx',
          'tts.json',
          'unicode_indexer.bin',
          'voice.bin',
          'LICENSE',
        ]
      : [
          pack.model,
          'tokens.txt',
          'MODEL_CARD',
          'espeak-ng-data/phontab',
          'espeak-ng-data/phondata',
        ];
  for (final essential in essentials) {
    if ((files['${pack.directory}/$essential'] ?? 0) <= 0) {
      throw const FormatException('Incomplete voice pack');
    }
  }
  return {'version': 1, 'sha256': pack.sha256, 'bytes': total, 'files': files};
}

bool _hasRequiredFiles(VoicePack pack, Map files) {
  final essentials = pack.isSupertonic
      ? [
          'duration_predictor.int8.onnx',
          'text_encoder.int8.onnx',
          'vector_estimator.int8.onnx',
          'vocoder.int8.onnx',
          'tts.json',
          'unicode_indexer.bin',
          'voice.bin',
          'LICENSE',
        ]
      : [
          pack.model,
          'tokens.txt',
          'MODEL_CARD',
          'espeak-ng-data/phontab',
          'espeak-ng-data/phondata',
        ];
  return essentials.every(
    (name) => (files['${pack.directory}/$name'] ?? 0) > 0,
  );
}
