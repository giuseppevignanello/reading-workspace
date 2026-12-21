import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/mobi.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// Synthetic books: no external fixtures or downloads.
Uint8List mobi({
  int compression = 1,
  int encoding = 65001,
  int encryption = 0,
  int version = 6,
  int flags = 0,
  List<List<int>>? records,
  int? textLength,
}) {
  final text = utf8.encode(
    '<h1>Chapter</h1><p>Café 😀 <a href="https://example.com">link</a></p><script>unsafe()</script>',
  );
  records ??= [text.sublist(0, 25), text.sublist(25)];
  final title = utf8.encode('My book');
  final header = Uint8List(0x110 + title.length);
  final h = ByteData.sublistView(header);
  h.setUint16(0, compression);
  h.setUint32(4, textLength ?? text.length);
  h.setUint16(8, records.length);
  h.setUint16(10, 4096);
  h.setUint16(12, encryption);
  header.setRange(16, 20, ascii.encode('MOBI'));
  h.setUint32(20, 0x100);
  h.setUint32(24, 2);
  h.setUint32(28, encoding);
  h.setUint32(36, version);
  h.setUint32(84, 0x110);
  h.setUint32(88, title.length);
  h.setUint32(0x68, 6);
  h.setUint16(0xf2, flags);
  header.setRange(0x110, header.length, title);
  final all = [header, ...records];
  final tableEnd = 78 + all.length * 8 + 2;
  final file = Uint8List(
    tableEnd + all.fold<int>(0, (sum, r) => sum + r.length),
  );
  final f = ByteData.sublistView(file);
  file.setRange(60, 68, ascii.encode('BOOKMOBI'));
  f.setUint16(76, all.length);
  var offset = tableEnd;
  for (var i = 0; i < all.length; i++) {
    f.setUint32(78 + i * 8, offset);
    file.setRange(offset, offset + all[i].length, all[i]);
    offset += all[i].length;
  }
  return file;
}

Uint8List epub() {
  final archive = Archive();
  for (final entry in {
    'META-INF/container.xml': '<container><rootfiles><rootfile full-path="book.opf"/></rootfiles></container>',
    'book.opf': '<package><metadata><title>My book</title></metadata><manifest><item id="one" href="one.xhtml"/><item id="two" href="two.xhtml"/></manifest><spine><itemref idref="two"/><itemref idref="one"/></spine></package>',
    'one.xhtml': '<p>Last chapter</p>',
    'two.xhtml':
        '<h1>Chapter</h1><p>Café 😀 <a href="https://example.com">link</a></p>',
  }.entries) {
    final bytes = utf8.encode(entry.value);
    archive.addFile(ArchiveFile(entry.key, bytes.length, bytes));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  test(
    'MOBI records, title, safe links and Unicode code-point locators',
    () async {
      final result = await LocalContent().document(mobi(), 'BOOK.MOBI');
      expect(result['type'], 'mobi');
      expect(result['title'], 'My book');
      expect(result['extracted_text'], 'Chapter\n\nCafé 😀 link');
      expect(result['passages'][1]['links'].single, {
        'text': 'link',
        'url': 'https://example.com',
        'start': 7,
        'end': 11,
      });
    },
  );
  test('PalmDOC literal runs, space pairs and overlapping references', () {
    expect(
      MobiBook.palmDoc(
        Uint8List.fromList([97, 98, 99, 0x80, 0x1b, 0xe1, 2, 0xc3, 0xa9]),
      ),
      [...ascii.encode('abcabcabc a'), 0xc3, 0xa9],
    );
    expect(
      MobiBook.palmDoc(Uint8List.fromList([97, 0x80, 0x0f])),
      ascii.encode('aaaaaaaaaaa'),
    );
  });
  test('PalmDOC MOBI decoding and Windows-1252 punctuation', () async {
    final raw = [
      ...ascii.encode('<p>'),
      0x93,
      0xe9,
      0x94,
      ...ascii.encode('</p>'),
    ];
    final packed = <int>[];
    for (final b in raw) {
      packed.addAll(b >= 128 ? [1, b] : [b]);
    }
    final result = await LocalContent().document(
      mobi(
        compression: 2,
        encoding: 1252,
        records: [packed],
        textLength: raw.length,
      ),
      'book.mobi',
    );
    expect(result['extracted_text'], '“é”');
  });
  test('MOBI strips trailing entries and multibyte overlap', () async {
    final raw = utf8.encode('<p>Text</p>');
    final bytes = mobi(
      flags: 3,
      records: [
        [...raw, 0, 12, 0x82],
      ],
      textLength: raw.length,
    );
    expect(
      (await LocalContent().document(bytes, 'book.mobi'))['extracted_text'],
      'Text',
    );
  });
  test(
    'malformed and unsupported MOBI inputs fail deterministically',
    () async {
      final cases = [
        Uint8List(0),
        mobi(encryption: 2),
        mobi(version: 8),
        mobi(compression: 17480),
        mobi(encoding: 42),
        mobi(textLength: MobiBook.textLimit + 1),
        mobi(
          records: [
            [0x80],
          ],
          compression: 2,
        ),
        mobi(
          records: [
            [0x80, 0x08],
          ],
          compression: 2,
        ),
        mobi(
          records: [
            [4, 1],
          ],
          compression: 2,
        ),
        mobi(
          records: [
            [0],
          ],
          flags: 2,
        ),
        mobi(
          records: [utf8.encode('<script>unsafe()</script>')],
          textLength: 25,
        ),
      ];
      final badOffset = mobi();
      ByteData.sublistView(badOffset).setUint32(86, 2);
      cases.add(badOffset);
      cases.add(Uint8List.sublistView(mobi(), 0, 110));
      for (final bytes in cases) {
        await expectLater(
          LocalContent().document(bytes, 'bad.mobi'),
          throwsFormatException,
        );
      }
    },
  );
  for (final extension in ['MOBI', 'EPUB']) {
    test(
      '$extension imports, annotates, retries and exports entirely offline',
      () async {
        final store = await LocalStore.open(
          0,
          databasePath: inMemoryDatabasePath,
        );
        final client = MockClient(
          (_) async => throw StateError('No transport allowed'),
        );
        try {
          final repo = WorkspaceRepository(
            WorkspaceApi(client: client),
            store,
            content: LocalContent(sourceClient: client),
          );
          final bytes = extension == 'MOBI' ? mobi() : epub();
          final doc = await repo.importLocal(bytes, 'book.$extension');
          expect(doc['extraction_status'], 'ready');
          expect(doc['type'], extension.toLowerCase());
          final id = doc['id'] as int;
          final uuid = await store.identity('documents', id);
          final passage = doc['passages'][1];
          await repo.highlight(id, '😀', {
            'passage_id': passage['id'],
            'start': 5,
            'end': 6,
          });
          await repo.createNote('Keep my note', documentId: id);
          final highlights = await store.all('highlights');
          await repo.retryLocal(doc);
          await repo.restoreMode();
          await repo.sync();
          expect(await store.identity('documents', id), uuid);
          expect(await store.all('highlights'), highlights);
          expect(
            (await store.get('documents', id))!['passages'],
            doc['passages'],
          );
          expect(await repo.download(id), bytes);
          final archive = ZipDecoder().decodeBytes(await store.exportArchive());
          expect(archive.find('files/$id.bin')!.content, bytes);
          final saved = jsonDecode(
            utf8.decode(archive.find('workspace.json')!.content),
          );
          expect(saved['notes'].single['body'], 'Keep my note');
          expect(saved['highlights'].single['selected_text'], '😀');
          expect(await store.pending(), isEmpty);
        } finally {
          client.close();
          await store.db.close();
        }
      },
    );
  }
  test(
    'failed MOBI preserves original, UUID and notes on retry/export',
    () async {
      final store = await LocalStore.open(
        0,
        databasePath: inMemoryDatabasePath,
      );
      final client = MockClient(
        (_) async => throw StateError('No transport allowed'),
      );
      try {
        final repo = WorkspaceRepository(
          WorkspaceApi(client: client),
          store,
          content: LocalContent(sourceClient: client),
        );
        final bytes = mobi(encryption: 1);
        final doc = await repo.importLocal(bytes, 'protected.mobi');
        final id = doc['id'] as int;
        expect(doc['extraction_status'], 'failed');
        expect(doc['type'], 'mobi');
        final uuid = await store.identity('documents', id);
        await repo.createNote('Retained', documentId: id);
        // An older installation can already have an extracted passage cached.
        // Seed that representation before creating its passage annotation.
        final passages = [
          {'id': 'p0', 'type': 'p', 'text': 'Prior quotation'},
        ];
        await store.put('documents', {
          ...doc,
          'passages': passages,
          'extracted_text': 'Prior quotation',
        });
        await repo.highlight(id, 'Prior quotation', {
          'passage_id': 'p0',
          'start': 0,
          'end': 15,
        });
        final highlights = await store.all('highlights');
        await expectLater(repo.retryLocal(doc), throwsFormatException);
        expect(await store.identity('documents', id), uuid);
        expect((await store.all('notes')).single['body'], 'Retained');
        expect((await store.get('documents', id))!['passages'], passages);
        expect(await store.all('highlights'), highlights);
        expect(await repo.download(id), bytes);
        expect(
          ZipDecoder()
              .decodeBytes(await store.exportArchive())
              .find('files/$id.bin')!
              .content,
          bytes,
        );
      } finally {
        client.close();
        await store.db.close();
      }
    },
  );
}
