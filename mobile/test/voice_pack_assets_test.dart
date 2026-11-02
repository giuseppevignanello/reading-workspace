import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/audio/voice_pack_catalog.dart';
import 'package:mobile/audio/voice_pack_store.dart';
import 'package:path/path.dart' as p;

// Optional acceptance of the real hash-pinned assets. Never downloads in tests.
const assets = String.fromEnvironment('VOICE_PACK_EVAL_DIR');
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final pack in voicePacks) {
    test(
      'real ${pack.locale} archive verifies, installs and reopens',
      () async {
        final root = await Directory.systemTemp.createTemp(
          'real-voice-pack-test-',
        );
        try {
          final store = VoicePackStore(
            root: () async => root,
            catalog: [pack],
            download: (_, output, _, _) async {
              await File(p.join(assets, pack.archive)).copy(output.path);
            },
          );
          await store.install(pack);
          expect(store.error, isNull);
          expect(
            await File(p.join(store.installed[pack.id]!, pack.model)).length(),
            greaterThan(18000000),
          );
          final reopened = VoicePackStore(
            root: () async => root,
            catalog: [pack],
          );
          await reopened.load();
          expect(reopened.installed.keys, [pack.id]);
          await store.remove(pack);
          expect(await root.list().toList(), isEmpty);
        } finally {
          await root.delete(recursive: true);
        }
      },
      skip: assets.isEmpty
          ? 'Pass --dart-define=VOICE_PACK_EVAL_DIR=PATH to existing archives'
          : false,
      timeout: const Timeout(Duration(minutes: 2)),
    );
  }
}
