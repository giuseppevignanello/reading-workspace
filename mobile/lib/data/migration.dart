import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import 'repository.dart';
import 'local_content.dart';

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
  static const premiumSnapshot = 'premium_snapshot_v1';

  Future<Map<String, dynamic>> snapshot({bool premium = false}) async {
    final key = premium ? premiumSnapshot : 'migration_snapshot';
    final saved = await repo.store.meta(key);
    if (saved != null) return Map<String, dynamic>.from(jsonDecode(saved));
    final workspaceId = await repo.store.workspaceId();
    final rows = <Map<String, dynamic>>[];
    final uuids = <String, Map<int, String>>{};
    return repo.store.db.transaction((tx) async {
      final records = await tx.query('records', orderBy: 'entity, id');
      for (final row in records) {
        await tx.insert('identities', {
          'entity': row['entity'],
          'id': row['id'],
          'uuid': const Uuid().v4(),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      for (final entity in entities) {
        uuids[entity] = {
          for (final row in await tx.query(
            'identities',
            where: 'entity=?',
            whereArgs: [entity],
          ))
            row['id'] as int: row['uuid'] as String,
        };
      }
      for (final row in records) {
        final entity = row['entity'] as String;
        if (!entities.contains(entity)) continue;
        final id = row['id'] as int;
        final payload = Map<String, dynamic>.from(
          jsonDecode(row['payload'] as String),
        );
        if (premium) {
          final remoteId = payload.remove('premium_remote_id');
          final version = payload.remove('premium_cloud_version');
          payload.remove('remote_id');
          payload.remove('cloud_version');
          if (remoteId != null) {
            payload['remote_id'] = remoteId;
            payload['cloud_version'] = version;
            // The server already has this immutable original.
            payload.remove('has_file');
            payload['local_dirty'] = payload['local_dirty'] == true;
          } else {
            payload['local_dirty'] = true;
          }
        }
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
          if (premium && payload['type'] == 'external') {
            payload.putIfAbsent('extraction_status', () => 'ready');
          }
          payload['collection_ids'] = [
            for (final group in payload['collections'] as List? ?? [])
              uuids['collections']![group['id']],
          ];
          payload['tag_ids'] = [
            for (final tag in payload['tags'] as List? ?? [])
              uuids['tags']![tag['id']],
          ];
        }
        final files =
            entity == 'documents' && (!premium || payload['remote_id'] == null)
            ? await tx.query('files', where: 'document_id=?', whereArgs: [id])
            : const [];
        final bytes = files.isEmpty ? null : files.single['bytes'] as List<int>;
        if (premium && payload['deleted_at'] != null && bytes == null) {
          payload.remove('has_file');
        }
        if (payload['has_file'] == true && bytes == null) {
          throw StateError(
            'Download the original file before switching modes.',
          );
        }
        final json = jsonEncode(payload);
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
      final snapshot = <String, dynamic>{
        'id': const Uuid().v4(),
        'workspace_id': workspaceId,
        'rows': rows,
      };
      await tx.insert('metadata', {
        'key': key,
        'value': jsonEncode(snapshot),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return snapshot;
    });
  }
}
