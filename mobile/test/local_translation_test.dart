import 'package:flutter_test/flutter_test.dart';

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/data/local_translation.dart';
import 'package:mobile/widgets/reader_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('native shortlist configuration omits the unsupported boolean flag', () {
    final config =
        jsonDecode(nativeTranslationConfig('/model', '/vocab', '/lex')) as Map;
    expect(config['shortlist'], ['/lex']);
    expect(config['vocabs'], ['/vocab', '/vocab']);
    expect(config['workspace'], 64);
  });
  test(
    'native batch holds the full output slack, including long sentences',
    () {
      final config = jsonDecode(
        nativeTranslationConfig('/model', '/vocab', '/lex'),
      ) as Map;
      // BatchingPool's constructor calls ABORT_IF when this is violated,
      // even for a one-word input. The former 256 * default 3 > 256 crashed.
      final bucketTokens =
          ((config['max-length-break'] as int) *
                  (config['max-length-factor'] as num))
              .toInt();
      expect(
        bucketTokens,
        lessThanOrEqualTo(config['mini-batch-words'] as int),
      );
      expect(config['max-length-break'], lessThanOrEqualTo(128));
      expect(config['cpu-threads'], 1);
    },
  );
  test(
    'memory pressure blocks native execution without leaving a crash marker',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'translation-safety-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final marker = File('${directory.path}/native-job.pending');
      var called = false;
      await expectLater(
        TranslationSafety(marker, lowMemory: () async => true).run(() async {
          called = true;
        }),
        throwsA(isA<TranslationUnavailable>()),
      );
      expect(called, isFalse);
      expect(await marker.exists(), isFalse);
    },
  );
  test(
    'interrupted native work warns once, then permits an explicit retry',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'translation-safety-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final marker = File('${directory.path}/native-job.pending');
      await marker.writeAsString('running');
      final safety = TranslationSafety(marker, lowMemory: () async => false);
      var called = false;
      await expectLater(
        safety.run(() async {
          called = true;
        }),
        throwsA(isA<TranslationUnavailable>()),
      );
      expect(called, isFalse);
      expect(
        await safety.run(() async {
          expect(await marker.readAsString(), 'running');
          return 'translation';
        }),
        'translation',
      );
      expect(await marker.exists(), isFalse);
      await expectLater(
        safety.run(() async => throw StateError('engine failure')),
        throwsStateError,
      );
      expect(await marker.exists(), isFalse);
    },
  );
  test(
    'registry uses hyphenated pairs; verified install then zero network',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'translation-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final content = utf8.encode('fixture model');
      final files = {
        for (final role in ['model', 'vocab', 'lexicalShortlist'])
          role: {
            'path': 'models/en-it/version/exported/$role.gz',
            'uncompressedSize': content.length,
            'uncompressedHash': sha256.convert(content).toString(),
          },
      };
      var requests = 0;
      final models = TranslationModels(
        directory: directory,
        clientFactory: () => MockClient((request) async {
          requests++;
          if (request.url.path.endsWith('models.json')) {
            return http.Response(
              jsonEncode({
                'models': {
                  'en-it': [
                    {
                      'architecture': 'base-memory',
                      'releaseStatus': 'Release',
                      'files': files,
                    },
                  ],
                },
              }),
              200,
            );
          }
          return http.Response.bytes(gzip.encode(content), 200);
        }),
      );
      await models.download('en', 'it', (_) {});
      expect(await models.installed('en-it'), isNotNull);
      expect(requests, 4);
      await models.download('en', 'it', (_) {});
      expect(requests, 4);
    },
  );
  test('sentence units preserve original code-point coverage', () {
    for (final text in [
      '',
      '😀 Hello world.  Next sentence!\nFine?',
      'One\nTwo',
      '...\n',
      'No punctuation',
    ]) {
      final units = translationUnits(text);
      expect(units.map((r) => r.text).join(), text);
      if (units.isNotEmpty) expect(units.last.end, text.runes.length);
    }
  });
  test(
    'translated selection references original sentence including Unicode',
    () {
      const original = '😀 Hello. Next.';
      final view = ReaderText.translated(original, [
        (text: 'Ciao 😀. ', start: 0, end: 9),
        (text: 'Avanti.', start: 9, end: 14),
      ]);
      final selection = view.selection(0, 4)!;
      expect(selection.start, 0);
      expect(selection.end, 9);
      expect(selection.quote, '😀 Hello. ');
      expect(view.displayRange(0, 9), (start: 0, end: 9));
    },
  );
  test('only necessary English pivot directions are used', () {
    final models = TranslationModels();
    expect(models.pairs('it', 'ca'), ['it-en', 'en-ca']);
    expect(models.pairs('en', 'es'), ['en-es']);
    expect(models.pairs('ca', 'ca'), isEmpty);
    expect(() => models.pairs('fr', 'it'), throwsArgumentError);
  });
}
