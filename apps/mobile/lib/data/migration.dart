import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:sqflite/sqflite.dart';

import 'repository.dart';
import 'local_content.dart';
import 'mode.dart';

/// Immutable, resumable upload; SQLite acknowledgement is one transaction.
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
    if (!repo.cloudActive) {
      throw StateError('An active subscription is required to migrate.');
    }
    final data = await snapshot();
    final rows = (data['rows'] as List).cast<Map<String, dynamic>>();
    final endpoint = 'migrations/${data['id']}';
    final state = Map<String, dynamic>.from(
      await repo.api.call(
        'migrations',
        method: 'POST',
        body: {
          'id': data['id'],
          'workspace_id': data['workspace_id'],
          'manifest': [
            for (final row in rows)
              {
                'entity': row['entity'],
                'local_id': row['local_id'],
                'payload_hash': row['payload_hash'],
                if (row.containsKey('file_hash')) 'file_hash': row['file_hash'],
                if (row.containsKey('file_size')) 'file_size': row['file_size'],
              },
          ],
        },
      ),
    );
    final received = (state['received'] as List? ?? [])
        .cast<Map<String, dynamic>>();
    final pending = rows
        .where(
          (row) => !received.any(
            (r) =>
                r['entity'] == row['entity'] &&
                r['local_id'] == row['local_id'] &&
                r['payload_hash'] == row['payload_hash'],
          ),
        )
        .toList();
    for (var i = 0; i < pending.length; i += 25) {
      if (!repo.cloudActive) {
        throw StateError(
          'Subscription expired; your local workspace is intact.',
        );
      }
      await repo.api.call(
        '$endpoint/records',
        method: 'POST',
        body: {
          'records': pending
              .skip(i)
              .take(25)
              .map(
                (r) => {
                  'entity': r['entity'],
                  'local_id': r['local_id'],
                  'payload_json': r['payload_json'],
                },
              )
              .toList(),
        },
      );
    }
    for (final row in rows.where((r) => r.containsKey('file_hash'))) {
      if (received.any(
        (r) =>
            r['entity'] == row['entity'] &&
            r['local_id'] == row['local_id'] &&
            r['file_hash'] == row['file_hash'],
      )) {
        continue;
      }
      if (!repo.cloudActive) {
        throw StateError('Subscription expired; originals remain local.');
      }
      final bytes = await repo.store.cachedFile(row['id']);
      if (bytes == null || LocalContent.hash(bytes) != row['file_hash']) {
        throw StateError('Original file changed.');
      }
      await repo.api.uploadBytes(
        '$endpoint/files/${row['local_id']}',
        bytes,
        'original.bin',
      );
    }
    final result = Map<String, dynamic>.from(
      await repo.api.call('$endpoint/complete', method: 'POST'),
    );
    if (result['status'] != 'completed' ||
        result['workspace_id'] != data['workspace_id']) {
      throw StateError('Cloud acknowledgement is incomplete.');
    }
    final maps = result['mappings'] is Map
        ? Map<String, dynamic>.from(result['mappings'])
        : <String, dynamic>{};
    final records = result['records'] is Map
        ? Map<String, dynamic>.from(result['records'])
        : <String, dynamic>{};
    for (final row in rows) {
      if (maps[row['entity']]?[row['local_id']] is! int ||
          records[row['entity']]?[row['local_id']] is! Map) {
        throw StateError('Cloud did not acknowledge every record.');
      }
    }
    if (!repo.cloudActive) {
      throw StateError('Subscription expired before acknowledgement.');
    }
    await repo.store.db.transaction((tx) async {
      final currentRows = await tx.query(
        'records',
        where: 'entity IN (?,?,?,?,?,?)',
        whereArgs: entities,
      );
      if (currentRows.length != rows.length) {
        throw StateError(
          'Local records changed during upload. Both versions are preserved.',
        );
      }
      for (final row in rows.where((r) => r.containsKey('file_hash'))) {
        final files = await tx.query(
          'files',
          where: 'document_id=?',
          whereArgs: [row['id']],
        );
        if (files.length != 1 ||
            LocalContent.hash(files.single['bytes'] as List<int>) !=
                row['file_hash']) {
          throw StateError(
            'Local original changed during upload. Both versions are preserved.',
          );
        }
      }
      for (final row in rows) {
        final current = await tx.query(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: [row['entity'], row['id']],
        );
        if (current.length != 1 ||
            (row['local_json'] != null &&
                current.single['payload'] != row['local_json'])) {
          throw StateError(
            'Local content changed during migration. Both versions are preserved; return to local mode and retry.',
          );
        }
      }

      for (final row in rows) {
        final entity = row['entity'] as String, id = row['id'] as int;
        await tx.delete(
          'records',
          where: 'entity=? AND id=?',
          whereArgs: [entity, id],
        );
        await tx.delete(
          'search_index',
          where: 'record_key=?',
          whereArgs: ['$entity:$id'],
        );
        await tx.delete(
          'identities',
          where: 'entity=? AND id=?',
          whereArgs: [entity, id],
        );
      }
      for (final row in rows) {
        final entity = row['entity'] as String;
        final record = Map<String, dynamic>.from(
          records[entity][row['local_id']],
        );
        final newId = entity == 'reading_progress'
            ? record['document_id'] as int
            : maps[entity][row['local_id']] as int;
        await tx.insert('identities', {
          'entity': entity,
          'id': newId,
          'uuid': row['local_id'],
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        await repo.store.writeRecord(tx, entity, {
          ...Map<String, dynamic>.from(
            jsonDecode(row['payload_json'] as String),
          ),
          ...record,
          'local_dirty': false,
          'remote_id': record['id'],
          'cloud_version': record['version'],
        }, key: newId);
        if (entity == 'documents') {
          final files = await tx.query(
            'files',
            where: 'document_id=?',
            whereArgs: [row['id']],
          );
          if (files.isNotEmpty) {
            await tx.delete(
              'files',
              where: 'document_id=?',
              whereArgs: [row['id']],
            );
            await tx.insert('files', {
              'document_id': newId,
              'bytes': files.single['bytes'],
            }, conflictAlgorithm: ConflictAlgorithm.replace);
          }
        }
      }
      await tx.delete('outbox');
      await tx.delete(
        'metadata',
        where: 'key IN (?,?,?)',
        whereArgs: ['migration_snapshot', 'dirty', 'sync_cursor'],
      );
      await tx.insert('metadata', {
        'key': 'mode',
        'value': 'synced',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
    repo.mode = WorkspaceMode.synced;
  }
}
