import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/local_backup.dart';
import 'package:mobile/data/migration.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:mobile/widgets/reader_annotations.dart';
import 'package:mobile/widgets/reader_links.dart';
import 'package:mobile/widgets/reader_text.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'passage_media_test.dart' show png;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('inline anchors preserve repeated labels, Unicode and normalized HTML spacing', () {
    final p = LocalContent.htmlPassages(
      '<p>😀 same <a href="/first">same <em>words</em></a> and '
      '<a href="/second">same\n words</a><br>end</p>',
      baseUri: Uri.parse('https://example.com/story'),
    ).single;
    expect(p['text'], '😀 same same words and same words\nend');
    final links = p['links'] as List;
    expect(links.map((l) => l['start']), [7, 22]);
    for (final link in links) {
      expect(
        String.fromCharCodes(
          (p['text'] as String).runes
              .skip(link['start'])
              .take(link['end'] - link['start']),
        ),
        'same words',
      );
    }
    final view = ReaderText(p['text']);
    final projected = readerLinks(p, view, 12, 25);
    expect(projected.length, 2);
    expect(projected.first.start, 0);
    expect(projected.last.end, 13);
    expect(view.selection(8, 18)?.quote, 'same words');
  });

  test('old labels resolve without modifying saved source; unsafe links stay inactive', () {
    final p = {
      'text': '😀 exact label',
      'links': [
        {'text': 'exact label', 'url': 'https://example.com'},
        {'text': '😀', 'url': 'javascript:alert(1)'},
      ],
    };
    final before = jsonEncode(p);
    expect(
      readerLinks(p, ReaderText(p['text'] as String), 0, 14).single.start,
      3,
    );
    expect(jsonEncode(p), before);
  });

  testWidgets(
    'inline text stays selectable and link taps coexist with highlights',
    (tester) async {
      final uri = Uri.parse('https://example.com/ref');
      final opened = <String>[];
      const channel = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'launch') {
          opened.add((call.arguments as Map)['url'] as String);
          return true;
        }
        return true;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReaderAnnotations(
              selectable: const SelectableText('A reference here'),
              annotations: const [ReaderAnnotation(2, 7)],
              links: [(start: 2, end: 11, uri: uri)],
              onOpenNote: (_) {},
            ),
          ),
        ),
      );
      final selectable = tester.widget<SelectableText>(
        find.byType(SelectableText),
      );
      expect(selectable.textSpan!.toPlainText(), 'A reference here');
      final spans = selectable.textSpan!.children!.cast<TextSpan>();
      expect(
        spans.where((s) => s.recognizer is TapGestureRecognizer).length,
        2,
      );
      expect(
        spans.firstWhere((s) => s.text == 'refer').style!.backgroundColor,
        const Color(0xffffd966),
      );
      final linkedSpan = spans.firstWhere(
        (s) => s.recognizer is TapGestureRecognizer,
      );
      (linkedSpan.recognizer as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      expect(opened, ['https://example.com/ref']);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    },
  );

  test('article recovers header biography and caches metadata cover outside readable body', () async {
    final calls = <Uri>[];
    final content = LocalContent(
      sourceClient: MockClient((r) async {
        calls.add(r.url);
        if (r.url.path == '/cover.png') {
          return http.Response.bytes(
            png,
            200,
            headers: {'content-type': 'image/png'},
          );
        }
        return http.Response(
          '<html><head><title>Research</title><meta property="og:image" content="/cover.png"></head>'
          '<body><nav>Do not include menu</nav><article><header><h1>Research</h1>'
          '<h2>A subtitle about reading.</h2><div class="authorBio__bio"><a href="/author">Anna</a> writes about books.</div></header>'
          '<main><p>${'Research and reading preserve knowledge in local archives. ' * 40}</p></main></article></body></html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      }),
    );
    addTearDown(content.sourceClient.close);
    final result = await content.article('https://example.com/story');
    expect(result['extracted_text'], contains('Anna writes about books.'));
    expect(result['extracted_text'], contains('A subtitle about reading.'));
    expect(result['extracted_text'], isNot(contains('Do not include menu')));
    expect(
      'Anna writes about books.'.allMatches(result['extracted_text']).length,
      1,
    );
    expect(result['featured_image']['src'], 'https://example.com/cover.png');
    expect(
      Uri.parse(result['featured_image']['data']).data!.contentAsBytes(),
      png,
    );
    expect(calls.length, 2);
  });

  test('declared EPUB cover outside spine is local, and an illustration is not guessed as cover', () async {
    for (final version in ['epub2', 'epub3', 'none']) {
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
          '<package><metadata><title>Book</title>${version == 'epub2' ? '<meta name="cover" content="art"/>' : ''}</metadata>'
          '<manifest><item id="chapter" href="chapter.xhtml"/><item id="art" href="cover.png" ${version == 'epub3' ? 'properties="cover-image"' : ''}/></manifest>'
          '<spine><itemref idref="chapter"/></spine></package>',
        ),
      );
      add(
        'OPS/chapter.xhtml',
        utf8.encode('<p>Source book text</p><img src="cover.png">'),
      );
      add('OPS/cover.png', png);
      final content = LocalContent(
        sourceClient: MockClient(
          (_) async => throw StateError('Network forbidden'),
        ),
      );
      addTearDown(content.sourceClient.close);
      final result = await content.document(
        Uint8List.fromList(ZipEncoder().encode(archive)),
        'book.epub',
      );
      if (version == 'none') {
        expect(result['featured_image'], isNull);
      } else {
        expect(
          Uri.parse(result['featured_image']['data']).data!.contentAsBytes(),
          png,
        );
      }
    }
  });

  test('manual cover preserves UUID, source bytes, text, annotations, recovery and exported records', () async {
    final store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    addTearDown(store.db.close);
    final api = WorkspaceApi(
      client: MockClient((_) async => throw StateError('Backend forbidden')),
    );
    addTearDown(api.client.close);
    final repo = WorkspaceRepository(api, store);
    addTearDown(repo.content.sourceClient.close);
    final original = Uint8List.fromList(utf8.encode('😀 Exact text'));
    final source = await repo.importLocal(original, 'book.txt');
    final id = source['id'] as int;
    final uuid = await store.identity('documents', id);
    final note = await repo.createNote('Preserved note', documentId: id);
    final snapshot = await WorkspaceMigrator(repo).snapshot();
    await repo.setFeaturedImage(id, png, 'cover.png');
    final after = (await store.get('documents', id))!;
    expect(after['passages'], source['passages']);
    expect(after['content_hash'], source['content_hash']);
    expect(await store.identity('documents', id), uuid);
    expect(await store.cachedFile(id), original);
    expect((await store.get('notes', note['id']))!['body'], 'Preserved note');
    expect(
      jsonDecode((await store.meta('migration_recovery_snapshot'))!)['id'],
      snapshot['id'],
    );
    expect(after['featured_image']['origin'], 'manual');
    final backup = LocalBackup.decode(await store.exportArchive());
    final directory = await Directory.systemTemp.createTemp('cover-restore-');
    final restored = await LocalStore.open(
      0,
      databasePath: '${directory.path}/restored.db',
    );
    addTearDown(() async {
      await restored.db.close();
      await directory.delete(recursive: true);
    });
    await backup.restore(restored);
    expect(
      (await restored.get('documents', id))!['featured_image'],
      after['featured_image'],
    );
    expect(await restored.identity('documents', id), uuid);
    expect(await restored.cachedFile(id), original);
    await repo.retryLocal(after);
    expect(
      (await store.get('documents', id))!['featured_image'],
      after['featured_image'],
    );
    final external = await repo.createExternalSource('Paper book');
    await repo.setFeaturedImage(external['id'], png, 'cover.png');
    final saved = (await store.get('documents', external['id']))!;
    expect(saved['has_file'], false);
    expect(saved['passages'], isNull);
    expect(saved['featured_image']['data'], after['featured_image']['data']);
    await expectLater(
      repo.setFeaturedImage(
        id,
        Uint8List(LocalContent.imageLimit + 1),
        'large.png',
      ),
      throwsFormatException,
    );
    await expectLater(
      repo.setFeaturedImage(id, Uint8List.fromList([1, 2, 3]), 'corrupt.png'),
      throwsFormatException,
    );
    await expectLater(
      repo.setFeaturedImage(id, png, 'unsafe.svg'),
      throwsFormatException,
    );
    expect(
      (await store.get('documents', id))!['featured_image'],
      after['featured_image'],
    );
  });
}
