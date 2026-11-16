import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/highlight_color.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  test(
    'colors, identities, notes and tombstones survive edits and reopen locally',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'highlight-colors-',
      );
      final path = '${directory.path}/workspace.db';
      var store = await LocalStore.open(0, databasePath: path);
      var requests = 0;
      final api = WorkspaceApi(
        client: MockClient((_) async {
          requests++;
          throw StateError('No transport');
        }),
      );
      try {
        var repo = WorkspaceRepository(api, store);
        const raw = '😀 First sentence. Second sentence.';
        final doc = <String, dynamic>{
          'id': -1,
          'title': 'Source',
          'content_hash': 'hash',
          'passages': [
            {'id': 'p0', 'text': raw},
          ],
        };
        await store.put('documents', doc);
        await store.put('notes', {'id': -2, 'body': 'Preserve note'});
        final locator = <String, dynamic>{
          'passage_id': 'p0',
          'start': 2,
          'end': 16,
          'content_hash': 'hash',
        };
        await repo.setHighlightColor(-1, [], HighlightColor.pink);
        expect(await store.meta('dirty'), isNull);
        await repo.saveHighlight(-1, 'First sentence', locator);
        final first = (await store.all('highlights')).single;
        final id = first['id'] as int;
        final uuid = await store.identity('highlights', id);
        expect(first['color'], 'pink');
        await repo.saveHighlight(-1, 'First sentence', locator);
        expect((await store.all('highlights')).length, 1);
        await repo.setHighlightColor(-1, [id], HighlightColor.blue);
        final edited = (await store.get('highlights', id))!;
        expect(edited['locator_json'], locator);
        expect(edited['selected_text'], first['selected_text']);
        expect(edited['version'], first['version'] + 1);
        expect(await store.identity('highlights', id), uuid);
        expect(edited['color'], 'blue');
        await store.db.close();
        store = await LocalStore.open(0, databasePath: path);
        repo = WorkspaceRepository(api, store);
        expect(await store.meta(HighlightColor.preferenceKey), 'blue');
        await repo.saveHighlight(-1, 'Second sentence', {
          'passage_id': 'p0',
          'start': 18,
          'end': 33,
          'content_hash': 'hash',
        });
        expect(
          (await store.all('highlights')).every((h) => h['color'] == 'blue'),
          isTrue,
        );
        await repo.removeHighlights(-1, [id]);
        final removed = (await store.get('highlights', id))!;
        expect(removed['metadata_json']['removed'], true);
        expect(removed['locator_json'], locator);
        expect(await store.identity('highlights', id), uuid);
        expect(await store.get('documents', -1), doc);
        expect((await store.get('notes', -2))!['body'], 'Preserve note');
        expect(await store.db.query('outbox'), isEmpty);
        await repo.sync();
        expect(requests, 0);
      } finally {
        await store.db.close();
        api.client.close();
        await directory.delete(recursive: true);
      }
    },
  );

  test('invalid ranges and cross-source edits do not overwrite saved highlights or color', () async {
    final store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
    final api = WorkspaceApi();
    final repo = WorkspaceRepository(api, store);
    try {
      await store.put('documents', {
        'id': -1,
        'passages': [
          {'id': 'p', 'text': '😀 exact'},
        ],
      });
      await repo.saveHighlight(-1, 'exact', {
        'passage_id': 'p',
        'start': 2,
        'end': 7,
      });
      final before = (await store.all('highlights')).single;
      await expectLater(
        repo.saveHighlight(-1, 'wrong', {
          'passage_id': 'p',
          'start': 2,
          'end': 7,
        }),
        throwsArgumentError,
      );
      await expectLater(
        repo.setHighlightColor(-2, [before['id']], HighlightColor.green),
        throwsStateError,
      );
      await expectLater(
        repo.setHighlightColor(-1, [before['id'], 999], HighlightColor.green),
        throwsStateError,
      );
      expect((await store.all('highlights')).single, before);
      expect(await store.meta(HighlightColor.preferenceKey), isNull);
      expect(HighlightColor.parse('legacy-custom'), HighlightColor.yellow);
    } finally {
      await store.db.close();
      api.client.close();
    }
  });
}
