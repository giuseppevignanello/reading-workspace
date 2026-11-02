import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/main.dart';

import 'reader_rendering_test.dart' show ReaderStore, ReaderRepository;

import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/migration.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/widgets/passage_media.dart';
import 'package:mobile/widgets/reader_annotations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/iZk9HQAAAABJRU5ErkJggg==',
);
final page =
    '<html><head><title>Illustrated article</title></head><body><article>'
    '<p>${'Reading research material and preserving sources. ' * 15}'
    '<a href="../reference">Reference</a></p><figure><img src="/figure.png" alt="A figure"></figure>'
    '<p>${'Another paragraph of reading and research. ' * 15}</p></article></body></html>';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('article media survives SQLite, export and frozen migration without backend calls', () async {
    final store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    addTearDown(store.db.close);
    final calls = <String>[];
    final content = LocalContent(
      sourceClient: MockClient((request) async {
        calls.add(request.url.toString());
        if (request.url.path == '/figure.png') {
          return http.Response.bytes(
            png,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response(page, 200, headers: {'content-type': 'text/html'});
      }),
    );
    addTearDown(content.sourceClient.close);
    final api = WorkspaceApi(
      client: MockClient((_) async => throw StateError('Backend forbidden')),
    );
    addTearDown(api.client.close);
    final repo = WorkspaceRepository(api, store, content: content);
    final doc = await repo.capture('https://example.com/news/story');
    final passages = doc['passages'] as List;
    final image = passages.expand((p) => p['images'] as List? ?? []).single;
    expect(image['src'], 'https://example.com/figure.png');
    expect(Uri.parse(image['data']).data!.contentAsBytes(), png);
    expect(
      passages.expand((p) => p['links'] as List? ?? []).single['url'],
      'https://example.com/reference',
    );
    expect(calls, [
      'https://example.com/news/story',
      'https://example.com/figure.png',
    ]);
    expect((await store.get('documents', doc['id']))!['passages'], passages);
    final snapshot = await WorkspaceMigrator(repo).snapshot();
    final payload = jsonDecode(
      (snapshot['rows'] as List).singleWhere(
        (r) => r['entity'] == 'documents',
      )['payload_json'],
    );
    expect(payload['passages'], passages);
    final exported = ZipDecoder().decodeBytes(await store.exportArchive());
    expect(
      exported.files.any(
        (f) =>
            f.isFile &&
            utf8
                .decode(f.content, allowMalformed: true)
                .contains(image['data']),
      ),
      isTrue,
    );
  });

  test(
    'media budget keeps migration headroom without changing text or locators',
    () {
      final passages = <Map<String, dynamic>>[
        {
          'id': 'p0',
          'type': 'p',
          'text': 'Exact source 😀',
          'images': [
            for (var i = 0; i < 3; i++)
              {
                'src': 'https://example.com/$i.png',
                'alt': 'Figure $i',
                'data': 'x' * 1500000,
              },
          ],
        },
      ];
      final before = LocalContent.contentHash(passages);
      LocalContent.fitImageBudget(passages);
      expect(
        jsonEncode(LocalContent.representation(passages)).length,
        lessThanOrEqualTo(3500000),
      );
      expect(LocalContent.contentHash(passages), before);
      expect(passages.single['id'], 'p0');
      expect(
        (passages.single['images'] as List).last['src'],
        'https://example.com/2.png',
      );
      expect((passages.single['images'] as List).last['alt'], 'Figure 2');
    },
  );

  test(
    'failed and oversized images keep article text and source URL',
    () async {
      for (final response in [
        http.Response('Denied', 403),
        http.Response(
          '<svg/>',
          200,
          headers: {'content-type': 'image/svg+xml'},
        ),
        http.Response.bytes(
          Uint8List(LocalContent.imageLimit + 1),
          200,
          headers: {'content-type': 'image/png'},
        ),
      ]) {
        final content = LocalContent(
          sourceClient: MockClient(
            (r) async => r.url.path == '/figure.png'
                ? response
                : http.Response(
                    page,
                    200,
                    headers: {'content-type': 'text/html'},
                  ),
          ),
        );
        final result = await content.article('https://example.com/story');
        expect(result['extraction_status'], 'ready');
        final image = (result['passages'] as List)
            .expand((p) => p['images'] as List? ?? [])
            .single;
        expect(image['data'], isNull);
        expect(image['alt'], 'A figure');
        content.sourceClient.close();
      }
    },
  );

  test(
    'EPUB resolves packaged images and external hyperlinks without a network',
    () async {
      final archive = Archive();
      void add(String name, List<int> bytes) =>
          archive.addFile(ArchiveFile(name, bytes.length, bytes));
      add(
        'META-INF/container.xml',
        utf8.encode(
          '<container><rootfiles><rootfile full-path="OPS/book.opf"/></rootfiles></container>',
        ),
      );
      add(
        'OPS/book.opf',
        utf8.encode(
          '<package><metadata><title>Book</title></metadata><manifest><item id="ch" href="chapter.xhtml"/></manifest><spine><itemref idref="ch"/></spine></package>',
        ),
      );
      add(
        'OPS/chapter.xhtml',
        utf8.encode(
          '<p>Book text <a href="https://example.com/ref">Book reference</a></p><img src="images/figure.png" alt="Book figure">',
        ),
      );
      add('OPS/images/figure.png', png);
      final content = LocalContent(
        sourceClient: MockClient((_) async => throw StateError('Offline')),
      );
      addTearDown(content.sourceClient.close);
      final result = await content.document(
        Uint8List.fromList(ZipEncoder().encode(archive)),
        'book.epub',
      );
      final passage = (result['passages'] as List).single;
      expect(
        Uri.parse(passage['images'].single['data']).data!.contentAsBytes(),
        png,
      );
      expect(passage['links'].single['url'], 'https://example.com/ref');
    },
  );

  for (final pages in [false, true]) {
    testWidgets('source reader exposes saved media in pages=$pages', (
      tester,
    ) async {
      final doc = <String, dynamic>{
        'id': -1,
        'title': 'Illustrated source',
        'type': 'epub',
        'passages': [
          {
            'id': 'p0',
            'type': 'p',
            'text': 'Source text with a Reference.',
            'links': [
              {'text': 'Reference', 'url': 'https://example.com/ref'},
            ],
            'images': [
              {
                'data': 'data:image/png;base64,${base64Encode(png)}',
                'alt': 'Saved figure',
              },
            ],
          },
        ],
      };
      final api = WorkspaceApi(
        client: MockClient((_) async => throw StateError('No backend')),
      );
      addTearDown(api.client.close);
      await tester.pumpWidget(
        MaterialApp(
          home: SourceReader(
            document: doc,
            repo: ReaderRepository(
              api,
              ReaderStore(
                doc,
                preferences: {'reader_mode': pages ? 'pages' : 'scroll'},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (pages) {
        await tester.tap(find.text('Images'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(PassageMedia), findsOneWidget);
      expect(
        tester
            .widgetList<ReaderAnnotations>(find.byType(ReaderAnnotations))
            .any((a) => a.links.isNotEmpty),
        isTrue,
      );
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets(
    'media shows saved images and fallback without duplicate link buttons',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PassageMedia({
              'images': [
                {
                  'data': 'data:image/png;base64,${base64Encode(png)}',
                  'alt': 'Saved figure',
                },
                {'alt': 'Unavailable figure'},
              ],
              'links': [
                {'text': 'Reference', 'url': 'https://example.com'},
                {'text': 'Unsafe', 'url': 'javascript:alert(1)'},
              ],
            }),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Unavailable figure'), findsOneWidget);
      expect(find.text('Reference'), findsNothing);
      expect(find.text('Unsafe'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
