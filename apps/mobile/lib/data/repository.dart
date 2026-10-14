import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';

import 'store.dart';
import 'api.dart';

class WorkspaceRepository {
  final WorkspaceApi api;
  final LocalStore store;
  bool syncing = false;
  String? syncError;
  WorkspaceRepository(this.api, this.store);
  int temporaryId() => -DateTime.now().microsecondsSinceEpoch;
  Future<void> stage(
    String type,
    String entity,
    Map<String, dynamic> record,
    Map<String, dynamic> payload,
  ) => store.stage(entity, record, {
    'id': const Uuid().v4(),
    'type': type,
    'entity': entity,
    'local_id': record['id'],
    'payload': jsonEncode(payload),
    'created_at': DateTime.now().microsecondsSinceEpoch,
  });
  Future<Map<String, dynamic>> capture(
    String url, {
    List<String> tags = const [],
    List<int> collectionIds = const [],
  }) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      throw ArgumentError('Enter a valid HTTP or HTTPS URL');
    }
    final record = {
      'id': temporaryId(),
      'title': uri.host,
      'type': 'web_article',
      'original_url': url,
      'captured_at': DateTime.now().toUtc().toIso8601String(),
      'extraction_status': 'queued',
      'reading_status': 'unread',
      'version': 1,
      'archived': false,
    };
    await stage('capture', 'documents', record, {
      'url': url,
      'tags': tags,
      'collection_ids': collectionIds,
    });
    return record;
  }

  Future<void> createNote(
    String body, {
    int? documentId,
    int? highlightId,
  }) async {
    final payload = {
      'body': body,
      'document_id': ?documentId,
      'highlight_id': ?highlightId,
    };
    await stage('create_note', 'notes', {
      'id': temporaryId(),
      ...payload,
      'version': 1,
    }, payload);
  }

  Future<void> updateNote(Map<String, dynamic> note, String body) => stage(
    'update_note',
    'notes',
    {...note, 'body': body, 'version': note['version'] + 1},
    {'entity_id': note['id'], 'version': note['version'], 'body': body},
  );
  Future<void> highlight(
    int documentId,
    String text,
    Map<String, dynamic> locator,
  ) async {
    final payload = {
      'document_id': documentId,
      'selected_text': text,
      'locator_json': locator,
      'color': 'yellow',
    };
    await stage('create_highlight', 'highlights', {
      'id': temporaryId(),
      ...payload,
      'version': 1,
    }, payload);
  }

  Future<void> progress(int documentId, String passage, double value) async {
    final previous = await store.get('reading_progress', documentId);
    final payload = {
      'document_id': documentId,
      'version': previous?['version'] ?? 0,
      'progress_value': value,
      'position_data_json': {'passage_id': passage},
    };
    await stage('progress', 'reading_progress', {
      'id': documentId,
      ...payload,
      'version': (payload['version'] as int) + 1,
    }, payload);
    final doc = await store.get('documents', documentId);
    if (doc != null) {
      await store.put('documents', {
        ...doc,
        'reading_status': value == 1 ? 'completed' : 'reading',
      });
    }
  }

  Future<void> archive(Map<String, dynamic> doc) => stage(
    'archive',
    'documents',
    {...doc, 'archived': true},
    {'entity_id': doc['id']},
  );
  Future<void> createCollection(String name) => stage(
    'create_collection',
    'collections',
    {'id': temporaryId(), 'name': name},
    {'name': name},
  );
  Future<void> organize(
    Map<String, dynamic> doc,
    List<int> ids,
    List<String> tags,
  ) async {
    final groups = await store.all('collections');
    await stage(
      'update_document',
      'documents',
      {
        ...doc,
        'version': doc['version'] + 1,
        'collections': groups.where((g) => ids.contains(g['id'])).toList(),
        'tags': tags.map((t) => {'name': t}).toList(),
      },
      {
        'entity_id': doc['id'],
        'version': doc['version'],
        'collection_ids': ids,
        'tags': tags,
      },
    );
  }

  Future<void> annotateHighlight(Map<String, dynamic> h, String text) => stage(
    'update_highlight',
    'highlights',
    {...h, 'version': h['version'] + 1, 'note_text': text},
    {'entity_id': h['id'], 'version': h['version'], 'note_text': text},
  );
  Future<void> sync() async {
    if (syncing) return;
    syncing = true;
    syncError = null;
    try {
      for (final operation in await store.pending()) {
        final latest = (await store.db.query(
          'outbox',
          where: 'id=?',
          whereArgs: [operation['id']],
        )).first;
        if (latest['current'] != null) {
          syncError = 'An edit needs your review in the outbox.';
          break;
        }
        try {
          final response = await api.call(
            'sync',
            method: 'POST',
            body: {
              'operations': [
                {
                  'id': latest['id'],
                  'type': latest['type'],
                  'payload': jsonDecode(latest['payload'] as String),
                },
              ],
            },
          );
          final result = Map<String, dynamic>.from(
            response['results'][0]['result'],
          );
          final entity = latest['entity'] as String;
          final localId = latest['local_id'] as int;
          final key = entity == 'reading_progress'
              ? result['document_id'] as int
              : result['id'] as int;
          final further = (await store.pending()).any(
            (op) =>
                op['id'] != latest['id'] &&
                op['entity'] == entity &&
                op['local_id'] == localId,
          );
          final optimistic = further ? await store.get(entity, localId) : null;
          await store.put(
            entity,
            optimistic == null ? result : {...optimistic, 'id': key},
            key: key,
          );
          if (localId != key) {
            await store.remove(entity, localId);
            await remap(entity, localId, key);
          }
          await store.db.delete(
            'outbox',
            where: 'id=?',
            whereArgs: [latest['id']],
          );
        } catch (e) {
          await store.db.update(
            'outbox',
            {
              'error': e.toString(),
              'current': e is ApiFailure && e.current != null
                  ? jsonEncode(e.current)
                  : null,
            },
            where: 'id=?',
            whereArgs: [latest['id']],
          );
          syncError = e.toString();
          break;
        }
      }
      final pending = await store.pending();
      final metadata = await store.db.query(
        'metadata',
        where: 'key=?',
        whereArgs: ['sync_cursor'],
      );
      final since = metadata.isEmpty ? null : metadata.first['value'] as String;
      String? until;
      int page = 1, lastPage = 1;
      do {
        final query = {'page': '$page', 'since': ?since, 'until': ?until};
        final response = await api.call(
          'sync?${Uri(queryParameters: query).query}',
        );
        until = response['cursor'];
        lastPage = response['last_page'] ?? 1;
        for (final entity in [
          'documents',
          'notes',
          'highlights',
          'reading_progress',
          'collections',
          'tags',
        ]) {
          for (final value in response[entity] as List) {
            final record = Map<String, dynamic>.from(value);
            final key = entity == 'reading_progress'
                ? record['document_id'] as int
                : record['id'] as int;
            if (pending.any(
              (op) => op['entity'] == entity && op['local_id'] == key,
            )) {
              continue;
            }
            await store.put(entity, record, key: key);
          }
        }
        page++;
      } while (page <= lastPage);
      // Only advance the watermark after every page has been applied. Inclusive second boundaries are safely replayed.
      await store.db.insert('metadata', {
        'key': 'sync_cursor',
        'value': until,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      syncError = e.toString();
    } finally {
      syncing = false;
    }
  }

  Future<void> remap(String entity, int oldId, int newId) async {
    for (final op in await store.pending()) {
      final payload = Map<String, dynamic>.from(
        jsonDecode(op['payload'] as String),
      );
      if (entity == 'documents' && payload['document_id'] == oldId) {
        payload['document_id'] = newId;
      }
      if (entity == 'highlights' && payload['highlight_id'] == oldId) {
        payload['highlight_id'] = newId;
      }
      if (op['entity'] == entity && payload['entity_id'] == oldId) {
        payload['entity_id'] = newId;
      }
      if (entity == 'collections' && payload['collection_ids'] is List) {
        payload['collection_ids'] = (payload['collection_ids'] as List)
            .map((v) => v == oldId ? newId : v)
            .toList();
      }
      await store.db.update(
        'outbox',
        {
          'payload': jsonEncode(payload),
          if ((op['entity'] == entity ||
                  (entity == 'documents' &&
                      op['entity'] == 'reading_progress')) &&
              op['local_id'] == oldId)
            'local_id': newId,
        },
        where: 'id=?',
        whereArgs: [op['id']],
      );
    }
    if (entity == 'documents') {
      for (final type in ['notes', 'highlights', 'reading_progress']) {
        for (final record in await store.all(type)) {
          if (record['document_id'] == oldId) {
            await store.put(type, {
              ...record,
              'document_id': newId,
            }, key: type == 'reading_progress' ? newId : null);
            if (type == 'reading_progress') {
              await store.remove(type, oldId);
            }
          }
        }
      }
    }
  }

  Future<void> resolveConflict(Map<String, dynamic> operation) async {
    final current = jsonDecode(operation['current'] as String);
    final payload = jsonDecode(operation['payload'] as String);
    payload['version'] = current['version'];
    await store.db.update(
      'outbox',
      {'payload': jsonEncode(payload), 'current': null, 'error': null},
      where: 'id=?',
      whereArgs: [operation['id']],
    );
  }

  Future<Uint8List> download(int id) async {
    final cached = await store.cachedFile(id);
    if (cached != null) return cached;
    final bytes = await api.file(id);
    await store.file(id, bytes);
    return bytes;
  }
}
