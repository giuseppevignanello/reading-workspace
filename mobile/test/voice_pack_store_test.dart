import 'dart:async';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/voice_pack_catalog.dart';
import 'package:mobile/audio/voice_pack_store.dart';
import 'package:path/path.dart' as p;

List<int> archiveBytes({String? extra, bool link = false}) {
  final archive = Archive();
  for (final name in [
    'model.onnx',
    'tokens.txt',
    'MODEL_CARD',
    'espeak-ng-data/phontab',
    'espeak-ng-data/phondata',
  ]) {
    archive.addFile(ArchiveFile('test-pack/$name', 3, [1, 2, 3]));
  }
  final tar = TarEncoder().encodeBytes(archive);
  if (extra == null) return BZip2Encoder().encodeBytes(tar);
  final tail = Archive()
    ..addFile(
      link
          ? ArchiveFile.symlink(extra, '../outside')
          : ArchiveFile(extra, 1, [42]),
    );
  // Concatenate actual tar entries, since Archive.addFile replaces duplicates.
  return BZip2Encoder().encodeBytes([
    ...tar.take(tar.length - 1024),
    ...TarEncoder().encodeBytes(tail),
  ]);
}

VoicePack packFor(List<int> bytes, {String? hash}) => VoicePack(
  id: 'test-v1',
  name: 'Test',
  locale: 'it-IT',
  archive: 'test-pack.tar.bz2',
  sha256: hash ?? sha256.convert(bytes).toString(),
  model: 'model.onnx',
  downloadBytes: bytes.length,
  attribution: 'Test fixture',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('voice-store-test-');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('inventory does not download; explicit install is verified, durable and removable', () async {
    final bytes = archiveBytes();
    final pack = packFor(bytes);
    var downloads = 0, drained = false;
    final store = VoicePackStore(
      root: () async => root,
      catalog: [pack],
      download: (_, output, _, progress) async {
        downloads++;
        await output.writeAsBytes(bytes);
        progress(bytes.length);
      },
      beforeRemove: () async {
        drained = true;
      },
    );
    await store.load();
    expect(downloads, 0);
    expect(store.installed, isEmpty);
    await store.install(pack);
    expect(store.error, isNull);
    expect(downloads, 1);
    expect(store.installed.keys, [pack.id]);
    final reopened = VoicePackStore(root: () async => root, catalog: [pack]);
    await reopened.load();
    expect(reopened.installed.keys, [pack.id]);
    await store.remove(pack);
    expect(drained, isTrue);
    expect(store.installed, isEmpty);
    expect(await root.list().toList(), isEmpty);
  });

  test('bad hashes never publish partial models and retry succeeds', () async {
    final bytes = archiveBytes();
    final pack = packFor(bytes);
    var corrupt = true;
    final store = VoicePackStore(
      root: () async => root,
      catalog: [pack],
      download: (_, output, _, _) async =>
          output.writeAsBytes(corrupt ? List.filled(bytes.length, 0) : bytes),
    );
    await store.install(pack);
    expect(store.installed, isEmpty);
    expect(store.error, 'voice_download_failed');
    expect(await root.list().toList(), isEmpty);
    corrupt = false;
    await store.install(pack);
    expect(store.installed.keys, [pack.id]);
  });

  for (final extra in [
    'test-pack/../../outside',
    '/absolute',
    'other/model.onnx',
    'test-pack/model.onnx',
  ]) {
    test('reject archive entry $extra', () async {
      final bytes = archiveBytes(extra: extra);
      final pack = packFor(bytes);
      final store = VoicePackStore(
        root: () async => root,
        catalog: [pack],
        download: (_, output, _, _) async {
          await output.writeAsBytes(bytes);
        },
      );
      await store.install(pack);
      expect(store.installed, isEmpty);
      expect(store.error, 'voice_download_failed');
      expect(await root.list().toList(), isEmpty);
    });
  }
  test('links cannot escape the staging directory', () async {
    final bytes = archiveBytes(extra: 'test-pack/link', link: true);
    final pack = packFor(bytes);
    final store = VoicePackStore(
      root: () async => root,
      catalog: [pack],
      download: (_, output, _, _) async {
        await output.writeAsBytes(bytes);
      },
    );
    await store.install(pack);
    expect(store.installed, isEmpty);
    expect(store.error, 'voice_download_failed');
  });

  test(
    'cancel and duplicate taps do not install or leave pending files',
    () async {
      final bytes = archiveBytes();
      final pack = packFor(bytes);
      final gate = Completer<void>();
      var calls = 0;
      final store = VoicePackStore(
        root: () async => root,
        catalog: [pack],
        download: (_, output, _, _) async {
          calls++;
          await gate.future;
          await output.writeAsBytes(bytes);
        },
      );
      final install = store.install(pack);
      while (calls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      await store.install(pack);
      store.cancel();
      gate.complete();
      await install;
      expect(calls, 1);
      expect(store.installed, isEmpty);
      expect(store.error, isNull);
      expect(await root.list().toList(), isEmpty);
    },
  );

  test(
    'interrupted installs and truncated installed assets are unavailable',
    () async {
      await Directory(p.join(root.path, '.pending-old')).create();
      final bytes = archiveBytes();
      final pack = packFor(bytes);
      final store = VoicePackStore(
        root: () async => root,
        catalog: [pack],
        download: (_, output, _, _) async {
          await output.writeAsBytes(bytes);
        },
      );
      await store.install(pack);
      final model = File(p.join(store.installed[pack.id]!, pack.model));
      await model.writeAsBytes([0]);
      final reopened = VoicePackStore(root: () async => root, catalog: [pack]);
      await reopened.load();
      expect(reopened.installed, isEmpty);
      expect(
        await Directory(p.join(root.path, '.pending-old')).exists(),
        isFalse,
      );
    },
  );

  test('catalog covers four languages with unique immutable voice IDs', () {
    expect(
      voicePacks.where((p) => !p.isSupertonic).map((p) => p.locale).toSet(),
      {'it-IT', 'es-ES', 'ca-ES', 'en-US'},
    );
    expect(voicePacks.map((p) => p.voiceId).toSet().length, voicePacks.length);
    for (final pack in voicePacks) {
      expect(pack.sha256, matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(
        pack.downloadBytes,
        lessThan(pack.isSupertonic ? 140 * 1000 * 1000 : 24 * 1000 * 1000),
      );
      expect(pack.url.scheme, 'https');
      expect(pack.url.host, 'github.com');
    }
  });
}
