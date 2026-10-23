import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mobile/data/api.dart';
import 'package:mobile/data/local_content.dart';
import 'package:mobile/data/repository.dart';
import 'package:mobile/data/store.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late LocalStore store;
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });
  setUp(() async {
    store = await LocalStore.open(0, databasePath: inMemoryDatabasePath);
  });
  tearDown(() => store.db.close());
  final html =
      '<html><head><title>Saved article</title></head><body><article>'
      '${List.generate(8, (i) => '<p>Paragraph $i explains reading, research and preserving source material for a useful personal library.</p>').join()}'
      '</article></body></html>';
  test(
    'capture retains collection and tag on extraction success and failure',
    () async {
      var fail = false;
      var backendCalls = 0;
      final repo = WorkspaceRepository(
        WorkspaceApi(
          client: MockClient((_) async {
            backendCalls++;
            throw StateError('Backend forbidden');
          }),
        ),
        store,
        content: LocalContent(
          sourceClient: MockClient(
            (_) async => fail
                ? http.Response('unavailable', 503)
                : http.Response(
                    html,
                    200,
                    headers: {'content-type': 'text/html'},
                  ),
          ),
        ),
      );
      await repo.createCollection('Research');
      final group = (await store.all('collections')).single;
      for (final failing in [false, true]) {
        fail = failing;
        final doc = await repo.capture(
          'https://example.com/$failing',
          tags: ['reading'],
          collectionIds: [group['id'] as int],
        );
        expect(doc['extraction_status'], failing ? 'failed' : 'ready');
        expect((doc['collections'] as List).single['id'], group['id']);
        expect((doc['tags'] as List).single['name'], 'reading');
        if (!failing) {
          final reopened = await store.get('documents', doc['id'] as int);
          expect(reopened!['passages'], isNotEmpty);
          expect(reopened['extracted_text'], contains('Paragraph 0'));
        }
      }
      await repo.sync();
      expect(backendCalls, 0);
    },
  );
  test(
    'shared retries reuse the saved source and never replace its annotations',
    () async {
      final repo = WorkspaceRepository(
        WorkspaceApi(),
        store,
        content: LocalContent(
          sourceClient: MockClient(
            (_) async => http.Response(
              html,
              200,
              headers: {'content-type': 'text/html'},
            ),
          ),
        ),
      );
      final first = await repo.capture(
        'https://example.com/shared',
        reuseExisting: true,
      );
      await repo.createNote('Retain my note', documentId: first['id']);
      final again = await repo.capture(
        'https://example.com/shared',
        extract: false,
        reuseExisting: true,
      );
      expect(again['id'], first['id']);
      expect((await store.all('documents')).length, 1);
      expect((await store.all('notes')).single['body'], 'Retain my note');
    },
  );
  test('failed sources retry without losing organization or retaining stale errors', () async {
    var offline = true;
    final repo = WorkspaceRepository(
      WorkspaceApi(),
      store,
      content: LocalContent(
        sourceClient: MockClient((_) async {
          if (offline) throw StateError('Offline');
          return http.Response(
            html,
            200,
            headers: {'content-type': 'text/html'},
          );
        }),
      ),
    );
    final failed = await repo.capture(
      'https://example.com/retry',
      tags: ['retained'],
    );
    expect(failed['extraction_status'], 'failed');
    offline = false;
    await repo.prepareArticle(failed['id']);
    final ready = (await store.get('documents', failed['id']))!;
    expect(ready['extraction_status'], 'ready');
    expect(ready['extraction_error_code'], isNull);
    expect((ready['tags'] as List).single['name'], 'retained');
  });
  test('concurrent preparation shares one fetch and retains edits made during download', () async {
    final response = Completer<http.Response>();
    final started = Completer<void>();
    var requests = 0;
    final repo = WorkspaceRepository(
      WorkspaceApi(),
      store,
      content: LocalContent(
        sourceClient: MockClient((_) {
          requests++;
          started.complete();
          return response.future;
        }),
      ),
    );
    final queued = await repo.capture(
      'https://example.com/concurrent',
      extract: false,
    );
    final first = repo.prepareArticle(queued['id']);
    final second = repo.prepareArticle(queued['id']);
    await started.future;
    await repo.organize(queued, [], ['while downloading']);
    response.complete(
      http.Response(html, 200, headers: {'content-type': 'text/html'}),
    );
    await Future.wait([first, second]);
    expect(requests, 1);
    final ready = (await store.get('documents', queued['id']))!;
    expect((ready['tags'] as List).single['name'], 'while downloading');
  });
  test(
    'standalone rejects upgrade while preserving active local extraction',
    () async {
      final response = Completer<http.Response>();
      final started = Completer<void>();
      var backendCalls = 0;
      final repo = WorkspaceRepository(
        WorkspaceApi(
          client: MockClient((_) async {
            backendCalls++;
            throw StateError('Stop after snapshot');
          }),
        ),
        store,
        content: LocalContent(
          sourceClient: MockClient((_) {
            started.complete();
            return response.future;
          }),
        ),
      );
      final queued = await repo.capture(
        'https://example.com/migrate',
        extract: false,
      );
      final preparation = repo.prepareArticle(queued['id']);
      await started.future;
      final upgrading = expectLater(
        repo.upgrade(1, {
          'active': true,
          'ends_at': DateTime.now()
              .add(const Duration(days: 1))
              .toUtc()
              .toIso8601String(),
        }),
        throwsStateError,
      );
      await Future<void>.delayed(Duration.zero);
      await repo.sync();
      expect(backendCalls, 0);
      response.complete(
        http.Response(html, 200, headers: {'content-type': 'text/html'}),
      );
      await preparation;
      await upgrading;
      expect(backendCalls, 0);
      expect(await store.meta('migration_snapshot'), isNull);
      final saved = (await store.get('documents', queued['id']))!;
      expect(saved['extraction_status'], 'ready');
      expect(saved['extracted_text'], contains('Paragraph 0'));
    },
  );
  test(
    'article accepts case-insensitive media types and follows redirects',
    () async {
      final visited = <String>[];
      final content = LocalContent(
        sourceClient: MockClient((request) async {
          visited.add(request.url.toString());
          if (visited.length == 1) {
            return http.Response('', 302, headers: {'location': '/final'});
          }
          return http.Response.bytes(
            utf8.encode(html),
            200,
            headers: {'content-type': 'Text/HTML; charset=UTF-8'},
          );
        }),
      );
      final result = await content.article('https://example.com/start');
      expect(result['extraction_status'], 'ready');
      expect(result['canonical_url'], 'https://example.com/final');
      expect(visited, [
        'https://example.com/start',
        'https://example.com/final',
      ]);
    },
  );
  test('URL is durable while source website is still downloading', () async {
    final download = Completer<http.Response>(), started = Completer<void>();
    final repo = WorkspaceRepository(
      WorkspaceApi(),
      store,
      content: LocalContent(
        sourceClient: MockClient((_) {
          started.complete();
          return download.future;
        }),
      ),
    );
    final capture = repo.capture('https://example.com/slow');
    await started.future;
    expect(
      (await store.all('documents')).single['extraction_status'],
      'queued',
    );
    download.complete(
      http.Response(html, 200, headers: {'content-type': 'text/html'}),
    );
    expect((await capture)['extraction_status'], 'ready');
  });
}
