import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/audio/speech_text.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/main.dart';
import 'package:mobile/widgets/paged_reader.dart';
import 'package:mobile/widgets/reader_text.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'reader_rendering_test.dart' show ReaderRepository, ReaderStore;

void main() {
  test('TXT imports retain exact whitespace, original bytes and note locators', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    addTearDown(store.db.close);
    var requests = 0;
    final api = WorkspaceApi(
      client: MockClient((_) async {
        requests++;
        throw StateError('Backend forbidden');
      }),
    );
    addTearDown(api.client.close);
    final content = LocalContent();
    addTearDown(content.sourceClient.close);
    final repo = WorkspaceRepository(api, store);
    for (final newline in ['\n', '\r\n', '\r']) {
      final source =
          '  😀 First  line$newline\tIndented$newline \t$newline$newline    Last  $newline';
      final bytes = Uint8List.fromList(utf8.encode(source));
      final parsed = await content.document(bytes, 'source.txt');
      final passages = parsed['passages'] as List;
      expect(passages, hasLength(2));
      expect(passages.map((p) => p['text']).join(), source);
      expect(parsed['extracted_text'], source);
      final doc = await repo.importLocal(bytes, 'source.txt');
      final saved = (await store.get('documents', doc['id']))!;
      expect(saved['passages'], passages);
      expect(await repo.download(doc['id']), bytes);
      final view = ReaderText(passages.first['text']);
      final start = view.text.indexOf('\t');
      final range = view.selection(start, view.text.length)!;
      final note = await repo.createNote(
        'Thought',
        documentId: doc['id'],
        sourceReference: {
          'document_id': doc['id'],
          'content_hash': saved['content_hash'],
          'quoted_text': range.quote,
          'locator_json': {
            'passage_id': 'p0',
            'start': range.start,
            'end': range.end,
          },
        },
      );
      expect(
        note['metadata_json']['source_reference']['quoted_text'],
        view.text.substring(start),
      );
      expect(await store.get('documents', doc['id']), saved);
    }
    expect(requests, 0);
  });

  test(
    'HTML and EPUB extraction retain explicit breaks and preformatted text',
    () {
      final passages = LocalContent.htmlPassages(
        '<p>First  line<br>Second&nbsp;&nbsp;line<br><br>Last</p>'
        '<pre>  😀 First\n\tIndented  code\n\n  Last  </pre>',
      );
      expect(passages, hasLength(2));
      expect(passages[0]['text'], 'First line\nSecond\u00a0\u00a0line\n\nLast');
      expect(passages[1]['type'], 'pre');
      expect(passages[1]['text'], '  😀 First\n\tIndented  code\n\n  Last  ');
    },
  );

  for (final pages in [false, true]) {
    for (final type in ['text', 'pdf', 'epub', 'mobi']) {
      testWidgets('preserves reader whitespace, $type pages=$pages', (
        tester,
      ) async {
        const raw = '\n  😀 First  line\r\n\tIndented\n \n    Last  \n';
        final document = <String, dynamic>{
          'id': -1,
          'type': type,
          'title': 'Formatted source',
          'passages': [
            {'id': 'p0', 'type': 'p', 'text': raw},
          ],
        };
        final store = ReaderStore(
          document,
          preferences: {'reader_mode': pages ? 'pages' : 'scroll'},
        );
        var requests = 0;
        final api = WorkspaceApi(
          client: MockClient((_) async {
            requests++;
            throw StateError('Backend forbidden');
          }),
        );
        addTearDown(api.client.close);
        await tester.pumpWidget(
          MaterialApp(
            home: SourceReader(
              document: document,
              repo: ReaderRepository(api, store),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<SelectableText>(
                find.byType(SelectableText).hitTestable().first,
              )
              .data,
          raw,
        );
        final dynamic reader = tester.state(find.byType(SourceReader));
        final spoken = reader.passageDisplay(
          document['passages'][0] as Map<String, dynamic>,
          forSpeech: true,
        ) as ReaderText;
        expect(
          spoken.text,
          ReaderText(raw, reflow: type == 'pdf', pdf: type == 'pdf').text,
        );
        final chunks = speechChunks('p0', spoken);
        expect(chunks, hasLength(type == 'pdf' ? 2 : 3));
        for (final chunk in chunks) {
          expect(
            chunk.source.quote,
            String.fromCharCodes(
              raw.runes
                  .skip(chunk.source.start)
                  .take(chunk.source.end - chunk.source.start),
            ),
          );
        }
        expect(document['passages'][0]['text'], raw);
        expect(requests, 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets(
    'page fragments retain every newline and indent across page boundaries',
    (tester) async {
      final source = List.generate(60, (i) => '  Line $i  😀\n\n').join();
      final key = GlobalKey<PagedReaderState>();
      final slices = <int, int>{};
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PagedReader(
              key: key,
              passages: [
                {'id': 'p0', 'type': 'p', 'text': source},
              ],
              display: (p) => ReaderText(p['text'] as String),
              style: (_) => const TextStyle(fontSize: 18, height: 1.5),
              fragmentBuilder: (_, display, start, end) {
                slices[start] = end;
                return SelectableText(display.text.substring(start, end));
              },
              onPosition: (_, _) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      var turns = 0;
      while (tester
              .widget<IconButton>(
                find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Next page',
                ),
              )
              .onPressed !=
          null) {
        await tester.tap(find.byTooltip('Next page'));
        await tester.pumpAndSettle();
        expect(++turns, lessThan(100));
      }
      final starts = slices.keys.toList()..sort();
      var end = 0;
      for (final start in starts) {
        expect(start, end);
        end = slices[start]!;
      }
      expect(end, source.length);
      expect(turns, greaterThan(1));
      expect(tester.takeException(), isNull);
    },
  );
}
