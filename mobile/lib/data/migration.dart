import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'repository.dart';
import 'local_content.dart';

/// Retained local snapshot format for recovery and a future explicit integration.
class WorkspaceMigrator {
  final WorkspaceRepository repo;
  WorkspaceMigrator(this.repo);
  static const entities = [
    'collections',
    'tags',
    'documents',
    'highlights',
    'notes',
    'reading_progress',
  ];
  Future<Map<String, dynamic>> snapshot() async {
    final saved = await repo.store.meta('migration_snapshot');
    if (saved != null) return Map<String, dynamic>.from(jsonDecode(saved));
    final rows = <Map<String, dynamic>>[];
    final uuids = <String, Map<int, String>>{};
    for (final entity in entities) {
      uuids[entity] = {};
      for (final row in await repo.store.db.query(
        'records',
        where: 'entity=?',
        whereArgs: [entity],
      )) {
        final id = row['id'] as int;
        uuids[entity]![id] = await repo.store.identity(entity, id);
      }
    }
    for (final entity in entities) {
      for (final row in await repo.store.db.query(
        'records',
        where: 'entity=?',
        whereArgs: [entity],
      )) {
        final id = row['id'] as int;
        final payload = Map<String, dynamic>.from(
          jsonDecode(row['payload'] as String),
        );
        if (payload['metadata_json'] is Map) {
          payload['metadata_json'] = {
            ...Map<String, dynamic>.from(payload['metadata_json']),
          }..remove('local_snapshot');
        }
        for (final pair in {
          'document_id': 'documents',
          'highlight_id': 'highlights',
        }.entries) {
          if (payload[pair.key] != null) {
            final uuid = uuids[pair.value]![payload[pair.key]];
            if (uuid == null) {
              throw StateError(
                'Missing local relationship; local data is unchanged.',
              );
            }
            payload[pair.key] = uuid;
          }
        }
        if (entity == 'documents') {
          payload['collection_ids'] = [
            for (final group in payload['collections'] as List? ?? [])
              uuids['collections']![group['id']],
          ];
          payload['tag_ids'] = [
            for (final tag in payload['tags'] as List? ?? [])
              uuids['tags']![tag['id']],
          ];
        }
        final json = jsonEncode(payload);
        final bytes = entity == 'documents'
            ? await repo.store.cachedFile(id)
            : null;
        if (payload['has_file'] == true && bytes == null) {
          throw StateError(
            'Download the original file before switching modes.',
          );
        }
        rows.add({
          'entity': entity,
          'id': id,
          'local_id': uuids[entity]![id],
          'payload_json': json,
          'local_json': row['payload'],
          'payload_hash': LocalContent.hash(utf8.encode(json)),
          if (bytes != null) 'file_hash': LocalContent.hash(bytes),
          if (bytes != null) 'file_size': bytes.length,
        });
      }
    }
    final snapshot = <String, dynamic>{
      'id': const Uuid().v4(),
      'workspace_id': await repo.store.workspaceId(),
      'rows': rows,
    };
    await repo.store.setMeta('migration_snapshot', jsonEncode(snapshot));
    return snapshot;
  }

  Future<void> run() async {
    throw StateError(
      'Cloud migration is deferred in the standalone mobile application.',
    );
  }
}
